# Was the GPU actually allowed to run during this boot? A console capture in, one verdict line out.
#
# A board temperature that stops moving is not a cool tablet. The governor reads the frozen feed as stale, takes the hard
# branch and pins the Adreno at its floor clock, so every clock/frame row measured on that boot measures the governor
# (docs/results-2026-11-29-the-thermal-adc-period-was-holding-the-gpu-at-160-mhz.md, and the same shape after the warm
# console reset of 2026-12-05). Run this before believing a choppiness row.
#   tooling/native/thermal-feed-round.ps1 -Tag ul123
#   tooling/native/thermal-feed-round.ps1 -Tag probe -Console logs\usb-console\live1205b.log
param([string]$Tag = 'feed', [string]$Console = '', [string]$ConsoleDir = 'logs\usb-console')
$ErrorActionPreference = 'Continue'
Set-Location (Join-Path $PSScriptRoot '..\..')
$log = 'logs\' + $Tag + '-thermalfeed.log'
function L($m) { $line = ('{0:HH:mm:ss} | {1}' -f (Get-Date), $m); Add-Content -Path $log -Value $line; Write-Host $line }
$src = $Console
if (-not $src) {
  # The resident capture writes under logs\usb-console\resident (capture-com.ps1 -Resident), so a search of the parent
  # alone handed the leg a four-hour-old round capture and it reported the feed missing on a boot whose feed was moving
  # (ul182acc 2026-12-08 18:01:50, while com-1208-1753.log carried 43 A830 rows).
  $newest = @(Get-ChildItem -Path $ConsoleDir -Filter '*.log' -Recurse -ErrorAction SilentlyContinue | Sort-Object LastWriteTime -Descending)
  if (-not $newest) { L ('thermal feed: missing | no console capture under ' + $ConsoleDir + ' | verdict: missing'); exit 1 }
  $src = $newest[0].FullName
}
if (-not (Test-Path $src)) { L ('thermal feed: missing | ' + $src + ' does not exist | verdict: missing'); exit 1 }
L ('reading ' + $src)
$py = @(python 'tooling/native/thermal-feed.py' $src 2>&1) -join ' '
L ($py -replace '\s+', ' ')
if ($py -match 'verdict: PASS') { exit 0 }
exit 1
