# The ESP is only writable from ABL fastboot, and getting there can need one hand on the power button (docs/results-2026-12-04-three-software-doors-*).
# Nobody should have to sit at the keyboard for that moment: this waits for the unit to appear on the wire and then runs the whole round -
# write, reboot, read the channel back, and ask the unit which fixes it now carries.
#   tooling/native/flash-on-arrival.ps1 -Esp out\persistent\ul110-audioguard.img -Expect d1532... -Tag ul110 [-Minutes 120]
#   tooling/native/flash-on-arrival.ps1 -SelfTest     # grade the watcher with no wire, no board and no write
param([string]$Esp = 'out\persistent\ul110-audioguard.img',
      [string]$Expect = '', [string]$Tag = 'arrival', [string]$Unit = '7ccdd855',
      [int]$Minutes = 120, [string]$PstoreTag = '', [switch]$SelfTest)
$ErrorActionPreference = 'Continue'
Set-Location (Join-Path $PSScriptRoot '..\..')
$PS = 'C:\WINDOWS\System32\WindowsPowerShell\v1.0\powershell.exe'
$F = 'out\pt33\platform-tools\fastboot.exe'
$log = 'logs\' + $Tag + '-arrival.log'
function L([string]$m) { $line = (Get-Date -Format 'MM-dd HH:mm:ss') + ' | ' + $m; Add-Content -Path $log -Value $line; $line }

# A fastboot line is `<serial> fastboot`; the serial has to be ours, or a phone that happens to be in fastboot would be flashed.
function Test-OnWire([string]$out) {
  foreach ($line in ($out -split "`r?`n")) {
    if ($line -match ('(^\s*' + [regex]::Escape($Unit) + '\b.*\bfastboot\b)')) { return $true }
  }
  return $false
}

if ($SelfTest) {
  $cases = @(
    @{ wire = ''; want = $false },
    @{ wire = 'List of devices attached'; want = $false },
    @{ wire = "e4a3f1c0`tfastboot"; want = $false },
    @{ wire = ($Unit + "`tfastboot"); want = $true },
    @{ wire = ("`r`n" + $Unit + ' fastboot' + "`r`n"); want = $true }
  )
  $bad = 0
  foreach ($c in $cases) { $got = (Test-OnWire $c.wire); if ($got -ne $c.want) { $bad++; Write-Output ('watcher: FAIL on ' + ($c.wire -replace "`r`n", '/')) } }
  # When a tag is asked for, the mailbox is read before the write: the boot that follows flashes into runs over the same
  # ring (k27 0055 keeps it through the reset, the next kernel fills it again), so after the write there is nothing left
  # of the boot that died. Order is the whole of the requirement, so the order is what is graded.
  $src = Get-Content $PSCommandPath -Raw
  $rd = $src.IndexOf('pstore-capture.ps1'); $wr = $src.IndexOf('esp-write-round.ps1 -ESP')
  if ($rd -lt 0 -or $wr -lt 0 -or $rd -gt $wr) { $bad++; Write-Output 'watcher: FAIL the pstore read is not ahead of the ESP write' }
  if ($bad) { Write-Output ('selftest: FAIL - ' + $bad + ' wrong verdict(s)'); exit 1 }
  Write-Output ('selftest: PASS - ' + $cases.Count + ' wire samples'); exit 0
}

# esp-write-round takes a leaf name and looks under out\persistent itself, so a full path handed here has to be reduced
# before it travels, or the round refuses an image that is sitting right there.
$EspLeaf = Split-Path $Esp -Leaf
if (-not (Test-Path $Esp)) { $Esp = Join-Path 'out\persistent' $EspLeaf }
if (-not (Test-Path $Esp)) { L ('the image is not here: ' + $Esp); exit 2 }
if (-not $Expect) { L ('no -Expect digest: refusing to write ' + (Split-Path $Esp -Leaf) + ' without knowing what should come back'); exit 3 }
L ('waiting for ' + $Unit + ' in fastboot, budget ' + $Minutes + ' min, image ' + (Split-Path $Esp -Leaf))
$until = (Get-Date).AddMinutes($Minutes)
$onWire = $false
$beats = 0
while ((Get-Date) -lt $until) {
  $wire = ''
  if (Test-Path $F) { $wire = ((& $F devices 2>&1) | Out-String) }
  if (Test-OnWire $wire) { $onWire = $true; break }
  $beats++
  if ($beats % 20 -eq 0) { L ('still waiting (' + (Get-Date -Format 'HH:mm') + ')') }
  Start-Sleep -Seconds 15
}
if (-not $onWire) { L 'the unit never came onto the wire: nothing was written'; exit 4 }
if ($PstoreTag) {
  # A park already costs one hand on the buttons, so that forced fastboot entry has to buy the evidence as well: the dead
  # boot's console lives in no-map RAM (k27 0055) until the next kernel starts writing over it. A board whose ABL does not
  # answer oem dump is flashed anyway - the read is a chance, not a gate.
  L ('reading the pstore mailbox as ' + $PstoreTag + ' before the write')
  & $PS -NoProfile -ExecutionPolicy Bypass -File tooling\native\pstore-capture.ps1 -Unit $Unit -Tag $PstoreTag -WaitSeconds 20 2>&1 |
    ForEach-Object { L ('  pstore: ' + $_) }
}
L ('the unit is in fastboot: writing ' + (Split-Path $Esp -Leaf))
& $PS -NoProfile -ExecutionPolicy Bypass -File tooling\native\esp-write-round.ps1 -ESP $EspLeaf -Expect $Expect -Tag $Tag -FromAbl 2>&1 |
  ForEach-Object { Add-Content -Path $log -Value ('    ' + ($_ -replace '\s+', ' ')) }
L ('esp-write-round exit=' + $LASTEXITCODE)
if ($LASTEXITCODE -ne 0) { L 'the write did not prove itself: stopping before any verdict'; exit 8 }
& $PS -NoProfile -ExecutionPolicy Bypass -File tooling\native\set-carriers.ps1 -Tag $Tag 2>&1 |
  ForEach-Object { Add-Content -Path $log -Value ('    ' + ($_ -replace '\s+', ' ')) }
$carriers = 'logs\' + $Tag + '-carriers.log'
if (Test-Path $carriers) { L ('carriers: ' + (((Get-Content $carriers | Select-String 'carrier ') | ForEach-Object { ($_.Line -split ' \| ')[1] -replace '^carrier ', '' }) -join '; ')) }
L 'arrival round finished'
