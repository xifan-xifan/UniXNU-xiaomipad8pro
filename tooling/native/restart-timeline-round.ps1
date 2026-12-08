# One asked-for restart, timed stage by stage, with the console held by the resident capture.
#   tooling/native/restart-timeline-round.ps1 -Name ul130rst1 [-ParkSeconds 900] [-ReturnSeconds 900]
# Why a separate round: cold-boot-round starts its own foreground capture, and the CDC-ACM port closes the moment the board
# resets, so the lines that name the halt stage (k27 0082/0083's piano-restart-failover prints, and the panic that the
# -panic build adds at the deadline) were never in the round's log - ul130-cold1 recorded 700 bytes across a whole restart.
# Here the resident capture keeps the ports, and this script only watches: it samples the four channels a restarting board
# answers on (console bytes, ping, ssh, fastboot) and records every transition with a host timestamp, then re-arms the
# installed system if the restart ends in ABL, and grades the boot it came back on.
# Nothing is written to the board beyond the restart it was asked for; the ABL re-arm is `--set-active=a` plus a reboot.
param([Parameter(Mandatory=$true)][string]$Name, [string]$Board = '', [int]$SshPort = 2222, [string]$Serial = '7ccdd855',
      [int]$SampleSeconds = 2, [int]$ParkSeconds = 900, [int]$ReturnSeconds = 900, [switch]$NoTrigger, [long]$PreBoot = 0)
$ErrorActionPreference = 'Continue'
$D = Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
Set-Location $D
$KEY = Join-Path $D 'retained\backups\usb-dev-key\dev2'
$FBX = Join-Path $D 'out\pt33\platform-tools\fastboot.exe'
$UKH = '-oUserKnownHostsFile=' + (Join-Path $env:TEMP 'piano-known-hosts')
$SSHC = @('-n', '-p', "$SshPort", '-i', $KEY, '-o', 'StrictHostKeyChecking=no', $UKH, '-o', 'BatchMode=yes', '-o', 'LogLevel=ERROR', '-o', 'ConnectTimeout=6')
$log = Join-Path $D ('logs\' + $Name + '-timeline.log')
$comdir = Join-Path $D 'logs\usb-console\resident'
function L([string]$m) { $line = (Get-Date -Format 'HH:mm:ss') + ' | ' + $m; Add-Content -Path $log -Encoding ascii -Value $line; $line }
function SshRemote([string]$cmd, [int]$tries = 1) {
  for ($i = 1; $i -le $tries; $i++) {
    $out = & ssh @SSHC ('root@' + $dev) $cmd 2>&1 | Out-String
    if ($out -notmatch 'refused|timed out|No route|closed|Could not resolve') { return @{ ok = $true; text = $out } }
    Start-Sleep -Seconds 3
  }
  return @{ ok = $false; text = $out }
}
function FindBoard {
  if ($Board) { return $Board }
  for ($i = 1; $i -le 4; $i++) {
    $seen = ((& D:\python3\python.exe 'tooling\native\find-tablet.py' 2>$null) | Out-String).Trim()
    if ($seen) { return (($seen -split "`r?`n")[0]).Trim() }
    Start-Sleep -Seconds 8
  }
  return ''
}
function FindLive {
  # The link-local address the round started with is stale after a restart, and a round that cannot follow it
  # burns its whole budget waiting on an address that no longer exists (2026-12-09 ul195acc: the board was back
  # in macOS at 169.254.97.214 while this loop kept sampling 169.254.101.190).
  $seen = ((& D:\python3\python.exe 'tooling/native/find-tablet.py' 2>$null) | Out-String).Trim()
  if ($seen) { return (($seen -split "`r`n")[0]).Trim() }
  return ''
}

function Ping([string]$addr) { try { $p = New-Object System.Net.NetworkInformation.Ping; return $p.Send($addr, 1000).Status -eq [System.Net.NetworkInformation.IPStatus]::Success } catch { return $false } }
function TcpOpen([string]$addr, [int]$port) {
  $c = New-Object Net.Sockets.TcpClient
  try { $r = $c.BeginConnect($addr, $port, $null, $null); return ($r.AsyncWaitHandle.WaitOne(900) -and $c.Connected) } catch { return $false } finally { $c.Close() }
}
function InFastboot { return (((& $FBX devices 2>&1) | Out-String) -match [regex]::Escape($Serial)) }
function ConsoleBytes {
  $sum = 0
  foreach ($f in @(Get-ChildItem (Join-Path $comdir 'com-*.log') -ErrorAction SilentlyContinue | Where-Object { $_.LastWriteTime -gt (Get-Date).AddMinutes(-90) })) { $sum += $f.Length }
  return $sum
}
if ($NoTrigger -and $PreBoot -gt 0) {
  # Watching a restart somebody else asked for: the board is already mid-teardown, so its ssh answer cannot be read here and
  # the boot it is leaving is the baseline the caller names (kern.boottime as printed by the round that triggered it).
  $preEpoch = "$PreBoot"
  if ($Board) { $dev = $Board } else { $dev = FindBoard }
  if (-not $dev) { L 'no board address and no -Board: nothing to watch'; exit 1 }
  L ("watching an in-flight restart of " + $dev + ", boot being left: " + $preEpoch)
} else {
  $dev = FindBoard
  if (-not $dev) { L 'no tablet on the LAN; nothing asked of the board'; exit 1 }
  $bt = SshRemote 'sysctl -n kern.boottime' 2
  if (-not $bt.ok) { L ("board " + $dev + " does not answer over ssh (" + ($bt.text -replace '\s+', ' ') + "); nothing asked"); exit 1 }
  $preEpoch = [regex]::Match($bt.text, 'sec = (\d+)').Groups[1].Value
  if (-not $preEpoch) { L ('unreadable kern.boottime: ' + ($bt.text -replace '\s+', ' ')); exit 1 }
}
$guard0 = [regex]::Match((SshRemote 'sysctl -n machdep.piano_boot_guard').text, '(?m)^.*$').Value
L ("board $dev boot " + $preEpoch + "; guard says " + $guard0.Trim())
$left = 210 - ([DateTimeOffset]::Now.ToUnixTimeSeconds() - [int64]$preEpoch)
if ($left -gt 0 -and -not ($NoTrigger -and $PreBoot -gt 0)) { L ("guard window: waiting out " + $left + " s of the healthy window before asking for a restart"); Start-Sleep -Seconds ([int]$left + 5) }
$b0 = ConsoleBytes
L ("resident console at " + $b0 + " bytes across the port-open window")
if ($NoTrigger) { L 'NoTrigger: watching only' } else {
  $label = 'com.unixnu.restart.' + (($Name -replace '[^A-Za-z0-9._-]', '-') -replace '^-+', '')
  $sub = SshRemote ('launchctl submit -l ' + $label + ' -- /sbin/shutdown -r +1 timeline-' + $Name)
  L ('trigger: submitted ' + $label + ' -> ' + (($sub.text -replace '\s+', ' ').Trim()))
}
$trigEpoch = [DateTimeOffset]::Now.ToUnixTimeSeconds()
$stages = [ordered]@{ console_silent = $null; ping_lost = $null; ssh_closed = $null; fastboot_seen = $null; rearm = $null; ssh_back = $null; healthy = $null }
function Mark([string]$k, [string]$extra) {
  if ($stages[$k]) { return }
  $stages[$k] = [DateTimeOffset]::Now.ToUnixTimeSeconds()
  L ((('+' + [int]($stages[$k] - $trigEpoch) + ' s ') + $k) + $(if ($extra) { ': ' + $extra } else { '' }))
}
$deadline = (Get-Date).AddSeconds($ParkSeconds + $ReturnSeconds)
$lastByte = $b0; $lastByteAt = Get-Date; $lastFb = $false; $rearmed = 0; $upStreak = 0; $follows = 0
while ((Get-Date) -lt $deadline) {
  $b = ConsoleBytes
  if ($b -gt $lastByte) { $lastByte = $b; $lastByteAt = Get-Date }
  if (-not $stages.console_silent -and ((Get-Date) - $lastByteAt).TotalSeconds -gt 45) { Mark 'console_silent' ('last byte ' + $lastByteAt.ToString('HH:mm:ss') + ', ' + $b + ' bytes total') }
  if (Ping $dev) { if ($stages.ping_lost -and -not $stages.ssh_closed) { } } elseif (-not $stages.ping_lost) { Mark 'ping_lost' $dev }
  $up = TcpOpen $dev $SshPort
  if (-not $up -and $follows -lt 2 -and ((Get-Date) - $lastByteAt).TotalSeconds -gt 20) {
    $fresh = FindLive
    if ($fresh -and $fresh -ne $dev) { L ('board: following it to ' + $fresh + ' (the address moved across the restart)'); $dev = $fresh; $follows++; $up = TcpOpen $dev $SshPort }
  }
  # ssh goes first and ping goes last: a restarting board answers ICMP from the kernel long after launchd has taken sshd,
  # so a ping requirement here would hide the first stage of a teardown (and hide a park, which is exactly what pings).
  if (-not $up -and -not $stages.ssh_closed -and -not $upStreak) { $upStreak = 1 } elseif ($up) { $upStreak = 0 } elseif ($upStreak) { $upStreak++ }
  if ($upStreak -ge 3 -and -not $stages.ssh_closed) { Mark 'ssh_closed' ("port " + $SshPort + " refused three samples in a row") }
  if (((Get-Date).Second % 5) -eq 0 -or -not $lastFb) {
    $fb = InFastboot
    if ($fb -and -not $stages.fastboot_seen) { Mark 'fastboot_seen' 'the board answered in ABL' }
    $lastFb = $fb
    if ($fb -and $stages.console_silent -and $rearmed -lt 2) {
      $rearmed++
      Mark 'rearm' ('set-active a and reboot, pass ' + $rearmed)
      ((& $FBX -s $Serial --set-active=a 2>&1) | Out-String).Trim() | ForEach-Object { L ('  slot: ' + $_) }
      ((& $FBX -s $Serial reboot 2>&1) | Out-String).Trim() | ForEach-Object { L ('  reboot: ' + $_) }
      Start-Sleep -Seconds 20
    }
  }
  if ($up -and $stages.ssh_closed -and -not $stages.ssh_back) { Mark 'ssh_back' ('port ' + $SshPort + ' answering again') }
  if ($stages.ssh_back -and -not $stages.healthy) {
    $p = SshRemote 'sysctl -n kern.boottime; sysctl -n machdep.piano_boot_guard'
    if ($p.ok) {
      $bs = [regex]::Match($p.text, 'sec = (\d+)').Groups[1].Value
      if ($bs -and [int64]$bs -gt [int64]$preEpoch) {
        $g = [regex]::Match($p.text, '(?m)^.*piano-boot-guard.*$').Value
        Mark 'healthy' ($g.Trim() + ' | boottime ' + $bs)
      }
    }
  }
  if ($stages.healthy) { break }
  Start-Sleep -Seconds $SampleSeconds
}
$slice = Join-Path $D ('logs\' + $Name + '-console.log')
$sl = ''
foreach ($f in @(Get-ChildItem (Join-Path $comdir 'com-*.log') -ErrorAction SilentlyContinue | Where-Object { $_.LastWriteTime -gt $lastByteAt.AddMinutes(-90) } | Sort-Object CreationTime)) {
  # A capture still owns its own file, so read what is there rather than throw: an exception here used to cost the slice and the timeline JSON.
  $txt = ''
  try { $txt = [IO.File]::ReadAllText($f.FullName) } catch { try { $txt = [IO.File]::ReadAllText($f.FullName, [Text.Encoding]::ASCII) } catch { L ('slice: ' + $f.Name + ' refused the read') } }
  if ($txt) { $sl += (($txt -split "`n") -join "`n") }
}
if ($sl) { Set-Content -Path $slice -Value $sl -Encoding ascii }
$hits = @(Select-String -Path $slice -Pattern 'piano-restart-failover|panic|halt_all_cpus|PSCI|watchdog' -ErrorAction SilentlyContinue | ForEach-Object { $_.Line.Trim() })
L ('console slice ' + (Get-Item $slice -ErrorAction SilentlyContinue).Length + ' bytes, ' + $hits.Count + ' lines matching the restart needles')
foreach ($h in ($hits | Select-Object -Last 12)) { L ('  | ' + $h.Substring(0, [Math]::Min(170, $h.Length))) }
$out = [ordered]@{ name = $Name; board = $dev; trigger_epoch = $trigEpoch; pre_boot = [int64]$preEpoch; guard_before = $guard0; stages = $stages; console_slice = $slice }
($out | ConvertTo-Json -Depth 5) | Set-Content -Encoding ascii -Path (Join-Path $D ('logs\' + $Name + '-timeline.json'))
if ($stages.healthy) { L 'VERDICT: the restart came back into the installed system'; exit 0 }
L 'VERDICT: the restart did not end in a healthy boot inside the budget'
exit 3
