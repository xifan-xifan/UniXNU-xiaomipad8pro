# One acceptance round over the Wi-Fi route: read state, write a marker, reboot, wait, read it back.
# The USB NCM return path freezes in the device-to-host direction, so this round never opens a COM
# port and never touches the USB gadget: everything goes through root SSH on en0.
#   tooling/native/wifi-round.ps1 -Marker ul15-cold1 -Note cold-boot-1-of-3
param([Parameter(Mandatory=$true)][string]$Marker,
      [string]$Note = "",
      [string]$Subnet = "192.168.31",
      [int]$Port = 2222,
      [int]$BootMinutes = 20,
      [int]$SettleSeconds = 150,
      [switch]$DryRun)
$ErrorActionPreference = "Continue"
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
    $o = (& ssh -n -p $Port -i $KEY -o StrictHostKeyChecking=no -o UserKnownHostsFile=$env:TEMP\piano-known-hosts -o BatchMode=yes -o ConnectTimeout=$waitS ("root@" + $ip) $cmd 2>&1 | Out-String)
    if ($LASTEXITCODE -eq 0 -and $o -notmatch "timed out|refused|No route") { return @{ ok = $true; text = $o } }
    if ($i -lt $tries) { Start-Sleep -Seconds 20 }
  }
  return @{ ok = $false; text = $o }
}

$prior = ""
if (Test-Path $ipfile) { $prior = (Get-Content $ipfile -First 1).Trim() }
$ip = Find-Tablet $prior
if (-not $ip) { Say ("ABORT: the tablet is not reachable on " + $Subnet + ".0/24 port " + $Port + ", no reboot issued"); Dump; exit 1 }
Say ("tablet at " + $ip + "  " + $Note)

$pre = SshRemote $ip "date +%s_%F_%T; sysctl -n kern.boottime vm.loadavg; sw_vers -productVersion"
if (-not $pre.ok) { Say ("ABORT: root shell failed before the reboot: " + (Flat $pre.text)); Dump; exit 1 }
$preBoot = (($pre.text -split "\r?\n")[1]).Trim()
Say ("before: " + (Flat $pre.text))

$sq = [char]39
$line = "PIANO-" + $Marker + " 2026-11-28 host=WIN01 wifi=" + $ip + " prev-boot=" + $preBoot + " " + $Note
$w = SshRemote $ip ("mkdir -p /Users/piano/Piano-marks; printf " + $sq + "%s\n" + $sq + " " + $sq + $line + $sq + " > /Users/piano/Piano-marks/" + $Marker + ".txt; sync; md5 -q /Users/piano/Piano-marks/" + $Marker + ".txt")
if (-not $w.ok) { Say ("ABORT: marker write failed: " + (Flat $w.text)); Dump; exit 1 }
$md5 = ""
foreach ($l in ($w.text -split "\r?\n")) { if ($l -match "^[0-9a-f]{32}") { $md5 = $l.Trim(); break } }
if (-not $md5) { Say ("ABORT: no md5 back from the marker write: " + (Flat $w.text)); Dump; exit 1 }
Say ("marker /Users/piano/Piano-marks/" + $Marker + ".txt md5=" + $md5)
if ($DryRun) { Say "dry run: marker written, no reboot issued"; Dump; exit 0 }

$r = SshRemote $ip "/sbin/shutdown -r +1"
Say ("reboot issued: " + (Flat $r.text))
Start-Sleep -Seconds $SettleSeconds

$deadline = (Get-Date).AddMinutes($BootMinutes)
$ip2 = ""
while ((Get-Date) -lt $deadline) {
  $cand = Find-Tablet $ip
  if ($cand) {
    $t = SshRemote $cand "date +%s" 1 8
    if ($t.ok) { $ip2 = $cand; break }
    Say ("port " + $Port + " answered on " + $cand + " but the shell is not ready")
  }
  Start-Sleep -Seconds 30
}
if (-not $ip2) { Say ("FAIL: no root shell " + $BootMinutes + " minutes after the reboot, tablet left alone"); Dump; exit 1 }
Set-Content -LiteralPath $ipfile -Value $ip2 -NoNewline
Say ("back at " + $ip2)

$back = SshRemote $ip2 ("sysctl -n kern.boottime; date +%s; uptime; md5 -q /Users/piano/Piano-marks/" + $Marker + ".txt; cat /Users/piano/Piano-marks/" + $Marker + ".txt")
Say ("after: " + (Flat $back.text))
$sq = [char]39
$afterLine = "written-after-boot host=WIN01 marker=" + $Marker
$post = SshRemote $ip2 ("mkdir -p /Users/piano/Piano-marks; printf " + $sq + "%s\n" + $sq + " " + $sq + $afterLine + $sq + " > /Users/piano/Piano-marks/" + $Marker + "-after.txt; sync; md5 -q /Users/piano/Piano-marks/" + $Marker + "-after.txt")
Say ("post-boot write: " + (Flat $post.text))

$backBoot = ""
$backMd5 = ""
$lines = $back.text -split "\r?\n"
if ($lines.Count -ge 1) { $backBoot = $lines[0].Trim() }
foreach ($l in $lines) { if ($l -match "^[0-9a-f]{32}") { $backMd5 = $l.Trim(); break } }
$rebooted = ($backBoot -ne $preBoot) -and ($backBoot -ne "")
$intact = ($backMd5 -eq $md5) -and ($md5 -ne "")
Say ("verdict: rebooted=" + $rebooted + " (boottime " + $preBoot + " to " + $backBoot + ")  marker-intact=" + $intact + " (" + $md5 + ")")
[void]$rows.Add("")
[void]$rows.Add("## raw before")
[void]$rows.Add($pre.text.Trim())
[void]$rows.Add("")
[void]$rows.Add("## raw after")
[void]$rows.Add($back.text.Trim())
[void]$rows.Add("")
[void]$rows.Add("## marker written before the reboot")
[void]$rows.Add($line)
Dump
Say ("log -> " + $log)
if (-not ($rebooted -and $intact)) { exit 2 }
