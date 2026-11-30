# Watch for the tablet to come back on any of the three paths a round can use, and say which one and when.
#   tooling/native/presence-watch.ps1 [-Minutes 20] [-Out logs\ul39-presence.log]
param([int]$Minutes = 20, [string]$Out = 'logs\ul39-presence.log')
$D = Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
Set-Location $D
$PT = Join-Path $D 'out\pt33\platform-tools'
function L([string]$m) { Add-Content -Path $Out -Value ((Get-Date -Format 'HH:mm:ss') + ' | ' + $m) }
L 'watch start'
$end = (Get-Date).AddMinutes($Minutes)
$seen = @{}
while ((Get-Date) -lt $end) {
  $fb = (((& (Join-Path $PT 'fastboot.exe') devices 2>&1) | Out-String) -match '7ccdd855')
  $ab = (((& (Join-Path $PT 'adb.exe') devices 2>&1) | Out-String) -match "`tdevice")
  $com = ([System.IO.Ports.SerialPort]::GetPortNames() | Measure-Object).Count
  $key = "fastboot=$fb adb=$ab comports=$com"
  if (-not $seen.ContainsKey($key)) { L $key; $seen[$key] = 1 }
  if ($fb -or $ab -or $com -gt 0) { L 'PRESENT: taking over is possible'; break }
  Start-Sleep -Seconds 2
}
L 'watch end'
