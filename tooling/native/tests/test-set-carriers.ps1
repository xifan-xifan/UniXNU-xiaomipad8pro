# Two things are pinned here, and both are about reading instead of about the tablet.
# 1. The carrier ledger grades five states off what a driver prints, and a read that came back without the thing it was
#    supposed to read has to grade READ FAILED rather than NOT CARRIED: the installed boot was first read as "no guard text"
#    through `ioreg -n PianoAudio -c PianoAudio -o plane`, which prints no properties at all without -l. Every leg that reads
#    the driver's live text shared that command, so a whole class of verdicts had been printing empty lines while looking
#    like measurements. The pin is the command, not the conclusion.
# 2. The acceptance table says which fixes are on the unit before it lets a row blame one of them.
#   powershell -NoProfile -ExecutionPolicy Bypass -File tooling/native/tests/test-set-carriers.ps1
$ErrorActionPreference = 'Stop'
Set-Location (Join-Path $PSScriptRoot '..\..\..')
$self = & powershell -NoProfile -ExecutionPolicy Bypass -File tooling/native/set-carriers.ps1 -SelfTest 2>&1
if ($LASTEXITCODE) { throw ('the carrier grader does not pass its own selftest: ' + (($self | Select-Object -Last 2) -join ' ')) }
if (-not (($self | Out-String) -match 'selftest: PASS')) { throw 'the selftest did not report a pass: ' + (($self | Select-Object -Last 1)) }

$car = [IO.File]::ReadAllText('tooling/native/set-carriers.ps1')
$acc = [IO.File]::ReadAllText('tooling/native/acceptance-summary.ps1')
$suite = [IO.File]::ReadAllText('tooling/native/overnight-suite.ps1')
foreach ($id in @('audio-guard-verdict', 'audio-charger-hold', 'damage-copies-off')) {
  if (-not $car.Contains("id = '" + $id + "'")) { throw ('the carrier ledger lost ' + $id) }
  if (-not $acc.Contains("'" + $id + "'")) { throw ('the acceptance table no longer rows ' + $id) }
}
foreach ($state in @('PRESENT', 'NOT ARMED', 'NOT CARRIED', 'READ FAILED', 'UNREACHABLE')) {
  if (-not $car.Contains("'" + $state + "'")) { throw ('the grader no longer names ' + $state) }
}
if (-not $car.Contains('ioreg -l -n PianoAudio')) { throw 'the live read lost -l, which is the flag that makes ioreg print properties at all' }
if ($car -match 'ioreg -n PianoAudio -c PianoAudio -o plane') { throw 'the property-blind ioreg read is back in the carrier tool' }
foreach ($leg in @('fullscreen-leg.ps1', 'element-fullscreen-round.ps1', 'fullscreen-audio-round.ps1')) {
  $txt = [IO.File]::ReadAllText('tooling/native/' + $leg)
  if ($txt -match 'ioreg -n PianoAudio -c PianoAudio -o plane') { throw ($leg + ' still reads the driver with a command that returns no properties') }
  if ($txt -notmatch 'ioreg -l -n PianoAudio') { throw ($leg + ' no longer reads the driver through -l, so its live text line prints empty') }
}
if ($suite -notmatch "set-carriers\.ps1") { throw 'the nightly suite never asks the unit what it carries, so the three rows could only ever be missing' }
if ($suite -notmatch "\$Prefix \+ '-carriers'") { throw 'the carriers leg writes to a log the table does not read' }
if (-not $acc.Contains("'not asked for'")) { throw 'an arm nobody installed would be graded as a failed fix instead of as not asked for' }
# 3. Two more reads that were quietly wrong: a boot-log predicate that travels as an ssh argument (the board's shell re-splits
#    the double quotes and the grep reads nothing), and kern.bootargs as the boot-argument view (it is the legacy 1024-byte
#    clip, so an argument in the ADT tail came back as NOT ARMED on a boot that had it). Both are pinned as commands too.
if ($car -notmatch 'sh -s') { throw 'the quoted boot-log read is back on the argument path, where the board shell re-splits it' }
if ($car -notmatch 'kern\.piano_bootargs') { throw 'the boot-argument view is the legacy clip alone, so a tail argument reads as NOT ARMED' }
if ($car -notmatch 'CONTROL=\$') { throw 'the boot-log read carries no positive control, so an empty log can be graded as a missing fix' }
foreach ($c in @('PianoAudio', 'NativeGopDisplay')) {
  if ($car -notmatch ("control = '" + $c + "'")) { throw ('the boot-log ledger lost its ' + $c + ' control line') }
}

# 4. The damage A/B chain is the leg that grades the white-control arm, and it greps for the same quoted predicate: every
#    `log show` it runs has to travel through stdin, or the predicate arrives broken and the arm can only read as not landed.
$chain = [IO.File]::ReadAllText('tooling/native/chain-damage-ab.ps1')
$lines = 0
foreach ($line in ($chain -split "`n")) {
  if ($line -notmatch 'log show') { continue }
  if ($line.TrimStart().StartsWith('#')) { continue }
  $lines++
  if ($line -notmatch 'BoardIn') { throw ('a log read travels as an ssh argument again: ' + $line.Trim().Substring(0, 46)) }
}
if ($lines -lt 2) { throw ('the damage chain has ' + $lines + ' log reads, and it lost the composition line that explains a miss') }
if ($chain -notmatch 'sh -s') { throw 'the damage chain has no stdin transport, so a quoted predicate cannot reach the board intact' }
# 5. The boot-log carriers prefer the PC's own capture of the boot console: `log show --last boot` mixes older boots into the
#    window (the clock jumps whenever the RTC is re-read), so an older boot's line can be read as an installed fix. The capture
#    reader is graded by the selftest, and the suite only forwards a capture its caller named.
if ($car -notmatch 'function Get-ConsoleRead') { throw 'the ledger no longer reads a boot console capture, so it is back to trusting the board log store alone' }
if ($car -notmatch '\[string\]\$ConsoleLog') { throw 'the capture cannot be named to the ledger, so every boot-log verdict is asked of the board again' }
if ($suite -notmatch '\$ConsoleLog') { throw 'the nightly suite drops the capture, so a cold boot grades its own carriers off the log store' }
Write-Output 'set carriers: all checks passed'
