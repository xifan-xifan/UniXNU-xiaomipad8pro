# Slot-hold check: does boot_a keep slot-successful=yes across macOS boots, and does the retry budget stop draining?
# One round = read the board, drop into ABL over the serial console, read the three A/B variables, reboot back to macOS.
# No writes to disk beyond the marker file. See docs/results-2026-11-29-the-slot-stays-successful-across-a-native-macos-boot.md
param([int]$Rounds = 2, [string]$Id = '7ccdd855', [string]$Port = 'COM5', [string]$Log = '',
      [string]$Key = 'retained\backups\usb-dev-key\dev2', [string]$Board = '169.254.80.2',
      [string]$Fastboot = 'out\pt33\platform-tools\fastboot.exe', [int]$BootSeconds = 420)
. (Join-Path $PSScriptRoot 'board-up.ps1')
$ErrorActionPreference = 'Continue'
Set-Location $PSScriptRoot\..\..
if (-not $Log) { $Log = "logs\slot-hold-$(Get-Date -Format yyyyMMdd-HHmmss).log" }
function Log($m) { ('{0:HH:mm:ss} {1}' -f (Get-Date), $m) | Add-Content -Path $Log -Encoding UTF8 }
function Str($blocks) { ($blocks | ForEach-Object { "$_" }) -join ' ' }
function Board($cmd) {
  Str (& ssh -n -p 2222 -i $Key -o StrictHostKeyChecking=no -o UserKnownHostsFile=$env:TEMP\piano-known-hosts -o BatchMode=yes -o LogLevel=ERROR `
        -o ConnectTimeout=10 -o ServerAliveInterval=5 -o ServerAliveCountMax=3 "root@$Board" $cmd 2>&1)
}
function Wait-Board([int]$Limit) {
  $end = (Get-Date).AddSeconds($Limit)
  while ((Get-Date) -lt $end) {
    $r = Board ($script:UpMarkerAsk + '; sysctl -n kern.boottime')
    if ($r -match $script:UpPattern) { return $r }
    Start-Sleep -Seconds 10
  }
  return 'BOARD UNREACHABLE'
}
function Get-Slot {
  foreach ($k in 'slot-successful:a', 'slot-unbootable:a', 'slot-retry-count:a') {
    $r = Str (& $Fastboot -s $Id getvar $k 2>&1)
    if ($r -match "$k`:([^;]+)") { Log ("  {0} = {1}" -f $k, $Matches[1].Trim()) } else { Log ("  {0} = unreadable: {1}" -f $k, $r) }
  }
}
function Wait-Abl {
  & "$PSScriptRoot\piano-console.ps1" -Port $Port -Line 'reset fastboot' -WaitSeconds 5 | Out-Null
  $end = (Get-Date).AddSeconds(180)
  while ((Get-Date) -lt $end) {
    if ((Str (& $Fastboot devices 2>&1)) -match $Id) { return $true }
    Start-Sleep -Seconds 3
  }
  return $false
}
Log ("hold check start: {0} round(s), id {1}, port {2}" -f $Rounds, $Id, $Port)
for ($i = 1; $i -le $Rounds; $i++) {
  $up = Wait-Board $BootSeconds
  if ($up -eq 'BOARD UNREACHABLE') { Log "round ${i}: board did not come back, stopping"; break }
  Log ("round {0} macOS: {1}" -f $i, $up)
  Log ('round {0} marks: {1}' -f $i, (Board 'cd /Users/piano/Desktop 2>/dev/null && md5 *.txt 2>&1'))
  if (-not (Wait-Abl)) { Log "round ${i}: no fastboot device after the console reset, stopping"; break }
  Log "round $i ABL A/B:"
  Get-Slot
  Str (& $Fastboot -s $Id reboot 2>&1) | Out-Null
  Log "round $i rebooted back to macOS"
}
Log 'hold check finished'
