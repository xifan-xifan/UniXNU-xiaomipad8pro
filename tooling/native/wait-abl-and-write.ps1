# Wait for the burnt retry budget to hand over an ABL door, then write ul99-ablentry through it.
#   background: tooling/native/wait-abl-and-write.ps1 [-WaitMinutes 40]
param([string]$ESP = 'ul99-ablentry.img', [string]$Expect = '0096b4dfe6bf73412291a43796e1245809323e05ce4b4591f1bddb179d227eb8', [string]$Tag = 'ul99abl', [int]$WaitMinutes = 40, [switch]$Boost)
$ErrorActionPreference = 'Continue'
Set-Location (Join-Path $PSScriptRoot '..\..')
$F = 'out\pt33\platform-tools\fastboot.exe'
$ID = '7ccdd855'
$log = "logs\$Tag-await-abl.log"
function L([string]$m) { $line = (Get-Date -Format 'HH:mm:ss') + ' | ' + $m; Add-Content -Path $log -Value $line; $line }
Remove-Item $log -ErrorAction SilentlyContinue
L "=== waiting up to $WaitMinutes minutes for the board in ABL fastboot, then writing $ESP ==="
$end = (Get-Date).AddMinutes($WaitMinutes)
$seen = $false
while ((Get-Date) -lt $end) {
  if ((((& $F devices 2>&1) | Out-String) -match $ID)) { $seen = $true; break }
  Start-Sleep 5
}
if (-not $seen) { L 'no fastboot device within the window; the budget is not spent yet, nothing written'; exit 2 }
L 'the board is in ABL fastboot; letting the burn round notice and let go of the wire'
Start-Sleep 25
foreach ($v in 'current-slot', 'slot-retry-count:a', 'slot-unbootable:a', 'slot-successful:a') { L ('at the door ' + $v + ' = ' + (((& $F getvar $v 2>&1) | Out-String) -replace '(?m)^.*Finished','' ).Trim()) }
$esp = $ESP; $expect = $Expect
if ($Boost) { $esp = 'ul100-gpuboost.img'; $expect = '0d8de003f6bb4435ef5f7f84840938894f179361185688a14cf8e618e9957217' }
L ('writing out\persistent\' + $esp)
& powershell.exe -NoProfile -ExecutionPolicy Bypass -File tooling/native/esp-write-round.ps1 -ESP $esp -Expect $expect -Tag $Tag -FromAbl 2>&1 | Out-Null
L ('esp-write-round exit=' + $LASTEXITCODE + ' (its own log is logs\' + $Tag + '-flash.log)')
exit $LASTEXITCODE