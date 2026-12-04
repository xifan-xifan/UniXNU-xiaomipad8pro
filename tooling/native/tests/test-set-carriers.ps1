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
# 6. The capture is the resident file, so the reader has to read a log another process is holding open. Slice the reader out and
#    hand it a file with an exclusive writer, which is the state the ul113 carriers met at 02:13.
$ck = $car.IndexOf('function Get-CaptureText')
$cz = $car.IndexOf('function Get-ConsoleRead')
if ($ck -lt 0 -or $cz -le $ck) { throw 'the capture reader is no longer marked in set-carriers.ps1' }
. ([scriptblock]::Create($car.Substring($ck, $cz - $ck)))
$lock = Join-Path $env:TEMP ('piano-capture-' + $PID + '.log')
[PscustomObject]@{} | Out-Null
try {
  [IO.File]::WriteAllText($lock, 'PianoAudio: dsp: a charger blip holds the stream' + [Environment]::NewLine)
  # The resident writer's own sharing: it keeps Write and grants ReadWrite, so share=Read (what ReadAllText asks for) is refused
  # while a reader that asks for ReadWrite is let straight in. Measured against the live capture on 2026-12-05.
  $holder = Join-Path $env:TEMP ('piano-capture-holder-' + $PID + '.ps1')
  # The body is built from single quotes on purpose: the writer's own variable name must reach the child shell intact.
  $body = '$f = [IO.File]::Open(@P@, ''Append'', ''Write'', ''ReadWrite''); $w = New-Object IO.StreamWriter($f)' + [Environment]::NewLine +
         '$w.WriteLine(''held''); $w.Flush(); Start-Sleep -Milliseconds 4000; $w.Dispose()'
  [IO.File]::WriteAllText($holder, $body.Replace('@P@', ('"' + $lock + '"')))
  $h = Start-Process (Join-Path $env:WINDIR 'System32\WindowsPowerShell\v1.0\powershell.exe') -ArgumentList @('-NoProfile','-ExecutionPolicy','Bypass','-File', $holder) -WindowStyle Hidden -PassThru
  $before = (Get-Item $lock).Length
  $t0 = (Get-Date)
  while ((Get-Item $lock).Length -le $before -and ((Get-Date) - $t0).TotalSeconds -lt 8) { Start-Sleep -Milliseconds 50 }
  if ((Get-Item $lock).Length -le $before) { throw 'the holder never wrote, so this test is not exercising a locked capture' }
  $got = Get-CaptureText $lock
  if ($got -notmatch 'charger blip') { throw ('a capture held by its writer still has to be read, got ' + $got.Length + ' characters') }
  $plain = ''
  try { $plain = [IO.File]::ReadAllText($lock) } catch { }   # the shape the reader exists to survive
  if ($plain.Length -gt 0) { throw 'the fixture no longer reproduces the locked capture, so this test would pass without the reader' }
  if ((Get-CaptureText (Join-Path $env:TEMP 'piano-capture-does-not-exist')) -ne '') { throw 'a missing capture is an empty read, not an exception' }
} finally { Remove-Item $lock, $holder -Force -ErrorAction SilentlyContinue }

if ($car -notmatch 'function Get-ConsoleRead') { throw 'the ledger no longer reads a boot console capture, so it is back to trusting the board log store alone' }
if ($car -notmatch '\[string\]\$ConsoleLog') { throw 'the capture cannot be named to the ledger, so every boot-log verdict is asked of the board again' }
if ($suite -notmatch '\$ConsoleLog') { throw 'the nightly suite drops the capture, so a cold boot grades its own carriers off the log store' }
# 7. The argument view has a clip, and the grader has to tell "past the clip" from "not armed". The ul113 boot showed a 1021-character
#    view and graded piano-audio-guard-recover=3 as NOT ARMED, which is a verdict about the reader, not about the image.
$gk = $car.IndexOf('function Grade-Carrier')
$gz = $car.IndexOf('if ($SelfTest)')
if ($gk -lt 0 -or $gz -le $gk) { throw 'the carrier grader is no longer marked in set-carriers.ps1' }
. ([scriptblock]::Create($car.Substring($gk, $gz - $gk)))
# The present sample has to print the argument itself, because that is the case being graded: a driver line that names its own
# argument (the charger line and the late-stop rule line both do) is proof even when the boot-argument view is the 1024-byte clip.
$clipEntry = [pscustomobject]@{ id = 'x'; find = 'the driver line'; boot_arg = 'piano-audio-guard-recover=3';
  proof = ''; control = 'PianoAudio'; present = 'PianoAudio: the driver line (piano-audio-guard-recover=3)'; absent = 'PianoAudio: mode: live' }
$clipState = (Grade-Carrier $clipEntry '' ([string]$clipEntry.absent) $true 1021).State
if ($clipState -ne 'NOT RECORDED') { throw ('a clipped argument view grades as ' + $clipState + ', which reads as a fix that was never asked for') }
$shortState = (Grade-Carrier $clipEntry '' ([string]$clipEntry.absent) $true 200).State
if ($shortState -ne 'NOT ARMED') { throw ('a short argument view grades as ' + $shortState + ', so the clip became an excuse for every missing fix') }
$shownState = (Grade-Carrier $clipEntry '' ([string]$clipEntry.present) $true 1021).State
if ($shownState -ne 'PRESENT') { throw ('a driver line that prints its own argument is still proof at a clip, got ' + $shownState) }
$argv = (Select-String -Path 'tooling/native/set-carriers.ps1' -Pattern 'Grade-Carrier \$e \$argsLine')
if (-not $argv) { throw 'the live grading loop does not pass the view length, so the clip rule only runs in the selftest' }

# 8. The table has a place for NOT RECORDED, or a clipped view drops the row out of the acceptance summary altogether.
$sum = [IO.File]::ReadAllText('tooling/native/acceptance-summary.ps1')
if ($sum -notmatch "'NOT RECORDED'") { throw 'the acceptance table has no state for a fix that could not be recorded, so it lands in missing' }

Write-Output 'set carriers: all checks passed'
