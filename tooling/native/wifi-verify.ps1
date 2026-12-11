# Verify a root shell after the tablet was booted through the PC side (fastboot flash + reboot),
# which is the half of a switch round that wifi-round.ps1 cannot cover because that script issues
# the reboot itself over SSH.  Waits for the Wi-Fi address, reads back state, checks that every
# marker listed with -ExpectMd5 is still byte-identical, then writes a new marker.
#   tooling/native/wifi-verify.ps1 -Marker ul16-rt1-back -ExpectMd5 "ul15-cold1.txt=5f3d..." 
param([Parameter(Mandatory=$true)][string]$Marker,
      [string]$Note = "",
      [string]$Subnet = "192.168.31",
      [int]$Port = 2222,
      [int]$WaitMinutes = 25,
      [int]$GraceSeconds = 240,
      [int]$SerialFixAfterMinutes = 6,
      [switch]$NoSerial,
      [string[]]$ExpectMd5 = @())
$ErrorActionPreference = "Continue"
# An empty -Marker used to run the whole script into the floor: no address wait, no read, no write, exit 0, and the
# round that called it reported PASS (12-02 12:43:20). Refuse instead.
if ($Marker.Trim() -eq "") { Write-Output "wifi-verify: -Marker is empty, so nothing would be read or written and this leg cannot report PASS"; exit 2 }
$D = Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
$PY = "D:\python3\python.exe"
$KEY = "E:\project\UniXNU-xiaomipad8pro\retained\backups\usb-dev-key\dev2"
$FIND = Join-Path $D "tooling\native\find-tablet.py"
$dir = Join-Path $D "logs\wifi-rounds"
if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Force -Path $dir | Out-Null }
$log = Join-Path $dir ($Marker + ".md")
$ipfile = Join-Path $dir "last-ip.txt"
$rows = New-Object Collections.ArrayList
function Flat([string]$s) { return ($s -replace "\s+", " ").Trim() }
function Say([string]$s) {
  $stamp = Get-Date -Format "HH:mm:ss"
  [void]$rows.Add("- " + $stamp + " " + $s)
  Write-Output ($stamp + " " + $s)
}
function Dump { [IO.File]::WriteAllLines($log, $rows, (New-Object Text.UTF8Encoding($false))) }
function Find-Tablet([string]$prior) {
  $a = @($FIND, "--subnet", $Subnet, "--port", ("" + $Port))
  if ($prior) { $a = $a + @("--prior", $prior) }
  $o = (& $PY @a 2>$null | Out-String).Trim()
  if ($o) { return (($o -split "\r?\n")[0]).Trim() }
  return ""
}
function SshRemote([string]$ip, [string]$cmd, [int]$tries = 1, [int]$waitS = 12) {
  $o = ""
  for ($i = 1; $i -le $tries; $i++) {
    $o = (& ssh -n -p $Port -i $KEY -o StrictHostKeyChecking=no -o UserKnownHostsFile=$env:TEMP\piano-known-hosts -o BatchMode=yes -o LogLevel=ERROR -o ConnectTimeout=$waitS ("root@" + $ip) $cmd 2>&1 | Out-String)
    if ($LASTEXITCODE -eq 0 -and $o -notmatch "timed out|refused|No route") { return @{ ok = $true; text = $o } }
    if ($i -lt $tries) { Start-Sleep -Seconds 20 }
  }
  return @{ ok = $false; text = $o }
}
$prior = ""
if (Test-Path $ipfile) { $prior = (Get-Content $ipfile -First 1).Trim() }
Say ("waiting " + $GraceSeconds + " s for the boot, then polling " + $Subnet + ".0/24 port " + $Port + " (last known " + $prior + ")")
Start-Sleep -Seconds $GraceSeconds
Dump
$deadline = (Get-Date).AddMinutes($WaitMinutes)
$ip = ""
# The USB serial root shell (the user pipe, tooling/native/piano-shell.ps1) answers even when Wi-Fi has gone quiet, so a
# leg that cannot find an address is not blind: it reads what the board thinks its address is, and after SerialFixAfterMinutes
# it is allowed one interface bounce and one normal reboot, both of which write nothing to disk. The board is left alone
# after that, which is what the unattended rule asks for.
$SHELL = Join-Path $D "tooling\native\piano-shell.ps1"
$PS = "powershell.exe"
function Serial([string]$cmd, [int]$wait = 14) {
  if ($NoSerial) { return "" }
  $o = (& $PS -NoProfile -ExecutionPolicy Bypass -File $SHELL -Command $cmd -WaitSeconds $wait 2>&1 | Out-String)
  return (Flat $o)
}
$start = Get-Date
$ip = ""
$round = 0
$fixed = 0
while ((Get-Date) -lt $deadline) {
  $cand = Find-Tablet $prior
  if ($cand) {
    $t = SshRemote $cand "date +%s" 1 8
    if ($t.ok) { $ip = $cand; break }
    Say ("port " + $Port + " answered on " + $cand + " but the shell is not ready")
  }
  $round++
  $mins = [math]::Round(((Get-Date) - $start).TotalMinutes, 1)
  if ($round % 4 -eq 0) { $q = 'ifconfig en0 | grep "inet " | head -2; uptime'; Say ("serial: " + (Serial $q)) }
  if ($mins -ge $SerialFixAfterMinutes -and $fixed -lt 2) {
    $fixed++
    if ($fixed -eq 1) { Say "recovery 1/2: bounce en0 through the serial shell (no disk writes)"; Say ("serial: " + (Serial "ifconfig en0 down; sleep 3; ifconfig en0 up; echo BOUNCED" 20)) }
    else { Say "recovery 2/2: normal reboot through the serial shell (no disk writes)"; Say ("serial: " + (Serial "shutdown -r now" 20)); Start-Sleep -Seconds 180; $GraceSeconds = 0 }
  }
  Start-Sleep -Seconds 30
  Dump
}
if (-not $ip) { Say ("FAIL: no root shell inside " + $WaitMinutes + " minutes" + $(if ($fixed) { "; recovery attempted " + $fixed + " time(s)" } else { "; serial silent, nobody could reach the board" })); Dump; exit 1 }
Set-Content -LiteralPath $ipfile -Value $ip -NoNewline
Say ("root shell up at " + $ip)

$st = SshRemote $ip "date +%s_%F_%T; sysctl -n kern.boottime vm.loadavg machdep.piano_boot_guard; sw_vers -productVersion; df -h /System/Volumes/Data | tail -1" 3 15
Say ("state: " + (Flat $st.text))
Dump
$boot = ""
$lines = $st.text -split "\r?\n"
if ($lines.Count -ge 2) { $boot = $lines[1].Trim() }

$bad = 0
# A caller may hand the list over as one comma-joined token (the splat through switch-round.ps1 and a bare
# -ExpectMd5List a=1,b=2 on the command line both do that), which used to be reported as one bad expectation and
# then "PASS" with nothing checked; split it here and count only the pairs that were really read back.
$pairs = @($ExpectMd5 | ForEach-Object { $_ -split ',' } | ForEach-Object { $_.Trim() } | Where-Object { $_ -ne '' })
$checked = 0
foreach ($pair in $pairs) {
  $checked++
  if ($pair -notmatch "^(.+)=([0-9a-f]{32})$") { Say ("SKIP bad expectation: " + $pair); continue }
  $name = $Matches[1]; $want = $Matches[2]
  $c = SshRemote $ip ("md5 -q /Users/piano/Piano-marks/" + $name) 2 12
  $got = ""
  foreach ($l in ($c.text -split "\r?\n")) { if ($l -match "^[0-9a-f]{32}") { $got = $l.Trim(); break } }
  if ($got -eq $want) { Say ("intact: " + $name + " " + $got) }
  else { $bad++; Say ("MISMATCH: " + $name + " want " + $want + " got '" + (Flat $c.text) + "'") }
}

$sq = [char]39
$line = "PIANO-" + $Marker + " host=WIN01 wifi=" + $ip + " boottime=" + $boot + " " + $Note
$w = SshRemote $ip ("mkdir -p /Users/piano/Piano-marks; printf " + $sq + "%s\n" + $sq + " " + $sq + $line + $sq + " > /Users/piano/Piano-marks/" + $Marker + ".txt; sync; md5 -q /Users/piano/Piano-marks/" + $Marker + ".txt; cat /Users/piano/Piano-marks/" + $Marker + ".txt") 2 15
Say ("marker written: " + (Flat $w.text))
Dump
if ($ExpectMd5.Count -gt 0 -and $checked -eq 0) { $bad++; Say ("no expectation was parseable: " + ($ExpectMd5 -join ' |')) }
Say ("verdict: boottime=" + $boot + "  markers-checked=" + $checked + " mismatches=" + $bad)
[void]$rows.Add("")
[void]$rows.Add("## raw state")
[void]$rows.Add($st.text.Trim())
[void]$rows.Add("")
[void]$rows.Add("## marker content")
[void]$rows.Add($line)
Dump
Say ("log -> " + $log)
if ($bad -gt 0) { exit 2 }
