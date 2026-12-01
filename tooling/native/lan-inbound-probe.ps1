# Decide, on a board the LAN cannot reach, which half is broken. The 2026-12-02 round left four candidates standing: the
# frame never reaches en0; it reaches the capture tap and no more; the stack reads it and does not answer; or the address
# configuration makes xnu refuse to answer. Every one of them is visible from the board's own serial root shell, which keeps
# answering while the network is dead, so this probe needs no ssh. It writes a named verdict, the raw serial evidence, and the
# four counts under their own labels so a prompt escape sequence cannot be mistaken for one of them.
#   tooling/native/lan-inbound-probe.ps1                    # quiet run; verdict on stdout and in logs\lan-inbound-<Tag>.json
#   tooling/native/lan-inbound-probe.ps1 -Peer 192.168.31.57 -Pings 20 -Tag ul48d
param([string]$Peer = '192.168.31.57', [string]$Board = '', [string]$Port = 'COM6', [string]$Tag = 'lan',
      [int]$Pings = 20, [int]$SerialWait = 18)
$ErrorActionPreference = 'Continue'
Set-Location $PSScriptRoot\..\..
$SHELL = Join-Path (Get-Location) 'tooling\native\piano-shell.ps1'
$ipfile = Join-Path (Get-Location) 'logs\wifi-rounds\last-ip.txt'
if (-not $Board) { if (Test-Path $ipfile) { $Board = (Get-Content $ipfile -First 1).Trim() } else { $Board = '192.168.31.98' } }
function Clean($s) { ($s -replace '\x1b\[[0-9;?]*[A-Za-z]', '' -replace "`r", '' -replace '\s+', ' ').Trim() }
function Serial([string]$cmd, [int]$wait = 0) {
  if (-not $wait) { $wait = $SerialWait }
  return (Clean (& powershell.exe -NoProfile -ExecutionPolicy Bypass -File $SHELL -Port $Port -Command $cmd -WaitSeconds $wait 2>&1 | Out-String))
}
function Count($text, [string]$label) { $m = [regex]::Match($text, ($label + '=(-?\d+)')); if ($m.Success) { return [int]$m.Groups[1].Value } else { return -1 } }
$V = [ordered]@{ at = (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'); tag = $Tag; peer = $Peer; board = $Board; state = 'inconclusive'; why = ''; pings_back = -1; requests = -1; replies = -1; refilled = 'unknown'; config = ''; capture = '' }
Write-Output ('board ' + $Board + ', peer ' + $Peer + ', serial ' + $Port)

# 1. What the board says its own configuration is, before anything is touched. The routes matter as much as the address: xnu
#    answers an ARP request only when the interface holding the target is also the interface the requester is reachable on.
$net = (($Peer -split '\.')[0..2] -join '\.')
$cfg = Serial "ifconfig en0 | grep -E 'inet |status'; netstat -rn -f inet | grep -E '$net|default' | head -6; sysctl -a 2>/dev/null | grep -E 'arp_only_for_directly_connected|arp_always_reply' | head -4" 24
Write-Output ('config: ' + $cfg)
$V.config = $cfg
if ($cfg -notmatch [regex]::Escape($Board)) { $V.why = 'the serial shell did not report the address this probe is aimed at (' + $Board + '), so nothing measured below is about this link' }
else {
  # 2. Both caches empty, so the only thing that can put the peer's entry back on the board is the peer's own traffic.
  Serial 'arp -d -a' 10 | Out-Null
  $before = Serial ("echo P=`$(arp -a -n | grep -c " + $Peer + ")") 14
  Write-Output ('peer entry on the board after the flush: ' + $before)
  # 3. Capture on the board, then the PC asks for the board repeatedly.
  Serial "rm -f /tmp/lan-probe.txt; (tcpdump -en -i en0 -c 80 arp > /tmp/lan-probe.txt 2>&1 &); echo CAPTURE-ON" 16 | Out-Null
  & arp -d $Board 2>&1 | Out-Null
  $ping = (ping -n $Pings -w 800 $Board 2>&1 | Out-String)
  if ($ping -match 'Received = (\d+)') { $V.pings_back = [int]$Matches[1] }
  Start-Sleep -Seconds 4
  # 4. Read the capture back under labels: R = lines naming the peer, Q = ARP requests for the board, P = replies the board
  #    sent, E = whether the peer's entry came back on the board by itself.
  $cap = Serial ("echo R=`$(grep -c '" + $Peer + "' /tmp/lan-probe.txt); echo Q=`$(grep -c 'who-has ' /tmp/lan-probe.txt); echo P=`$(grep -c 'Reply' /tmp/lan-probe.txt); echo E=`$(arp -a -n | grep -c " + $Peer + ")") 30
  Write-Output ('capture: ' + $cap)
  $V.capture = $cap
  $V.requests = Count $cap 'Q'; $V.replies = Count $cap 'P'
  $e = Count $cap 'E'; if ($e -ge 0) { $V.refilled = $(if ($e -gt 0) { 'yes' } else { 'no' }) }
  if ($V.requests -lt 0 -or $V.replies -lt 0) { $V.why = 'the capture did not read back under its labels: ' + $cap }
  elseif ($V.replies -gt 0 -or $V.pings_back -gt 0) { $V.state = 'answered'; $V.why = 'the board put ' + $V.replies + ' ARP replies on the wire and ' + $V.pings_back + ' of ' + $Pings + ' pings came back, so this link answers right now; ask again the moment it goes quiet and compare' }
  elseif ($V.requests -eq 0) { $V.state = 'request-never-arrives'; $V.why = 'the capture saw no ARP from the peer at all, so the frames stop in the air or in the driver before the tap' }
  elseif ($V.refilled -eq 'yes') { $V.state = 'in-stack-no-reply'; $V.why = 'the peer entry came back on the board, which means the stack read the request, and still nothing was answered - xnu is refusing, so the routes and the arp knobs in the config line above are the next read' }
  else { $V.state = 'tap-only'; $V.why = 'the request was captured but the board learned nothing from it and answered nothing, so the frame stops at the capture tap and never reaches the protocol stack' }
}
$out = Join-Path (Get-Location) ('logs\lan-inbound-' + $Tag + '.json')
($V | ConvertTo-Json -Compress) | Set-Content -LiteralPath $out -Encoding UTF8
Write-Output ($V.state.ToUpper() + ' - ' + $V.why)
Write-Output ('wrote ' + $out)
if ($V.state -eq 'answered') { exit 0 } elseif ($V.state -eq 'inconclusive') { exit 3 } else { exit 1 }
