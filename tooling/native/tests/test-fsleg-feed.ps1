# Does the fullscreen leg's feed rule read the driver's counters the way it claims? Nothing here copies the parsing: the rule is
# sliced out of tooling/native/fullscreen-leg.ps1 at run time and fed the driver's own words, one pair in which the periods kept
# growing and one pair in which they did not. A churn that filled the speaker must pass, a churn that fed nothing must fail, and a
# round that never got the read must say UNKNOWN rather than guess.
#   powershell -NoProfile -ExecutionPolicy Bypass -File tooling/native/tests/test-fsleg-feed.ps1
$ErrorActionPreference = 'Stop'
Set-Location (Join-Path $PSScriptRoot '..\..\..')
$leg = Get-Content -Raw 'tooling\native\fullscreen-leg.ps1'
$ak = $leg.IndexOf('# --- the feed rule')
$az = $leg.IndexOf('# --- end of the feed rule ---')
if ($ak -lt 0 -or $az -le $ak) { throw 'the feed rule is no longer marked in fullscreen-leg.ps1' }
. ([scriptblock]::Create($leg.Substring($ak, $az - $ak)))

# Exactly what liveSummary publishes (package/PianoAudio/AudioDsp.cpp:299), as ioreg prints it.
$before = '    "piano-audio-live" = "level 9: speaker Up (1 starts, 41120 periods, 40980 with sound, 2 underruns, 4 slips), mic Down (0 starts, 0 periods); frames offered 8820000, taken 8819968, dropped 0; speaker protection active (3 starts, 0 fallbacks, 41 live reads); guard run, quiet holds 0"'
$after = '    "piano-audio-live" = "level 9: speaker Up (1 starts, 42320 periods, 42180 with sound, 3 underruns, 9 slips), mic Down (0 starts, 0 periods); frames offered 9050000, taken 9049900, dropped 12; speaker protection active (3 starts, 0 fallbacks, 41 live reads); guard run, quiet holds 0"'
$f0 = AudioFeed $before; $f1 = AudioFeed $after
if (-not $f0.Ok -or -not $f1.Ok) { throw ('a real liveSummary line must parse, got Ok=' + $f0.Ok + '/' + $f1.Ok) }
if ($f0.Periods -ne 41120 -or $f0.Sound -ne 40980 -or $f0.Underruns -ne 2 -or $f0.Slips -ne 4) { throw 'the counters were not read from the line they are in' }
if ($f0.Guard -ne 'run' -or $f1.Dropped -ne 12) { throw 'the guard state and the dropped-frame counter must come off the same line' }
$g = FeedGrade $f0 $f1
if ($g.State -ne 'PASS') { throw ('a churn that kept filling the speaker must not be called a starvation, got ' + $g.State) }
if ($g.Why -notmatch '1200 periods with sound') { throw ('the delta must be quoted, got: ' + $g.Why) }
if ($g.Why -notmatch '1 underruns and 5 slips') { throw ('the underrun and slip deltas must be quoted too, got: ' + $g.Why) }

# The reported shape: the picture keeps moving, the sound does not. The periods with sound stand still while the panel is fine.
$stalled = $before.Replace('41120 periods, 40980 with sound', '41121 periods, 40980 with sound')
$g2 = FeedGrade $f0 (AudioFeed $stalled)
if ($g2.State -ne 'FAIL') { throw ('a churn that fed no sound at all must fail, got ' + $g2.State) }
if ($g2.Why -notmatch 'guard run') { throw ('the guard state belongs in the failure, got: ' + $g2.Why) }

# A read that never reached the driver is neither a pass nor a failure.
foreach ($bad in @('', 'ioreg: unable to find PianoAudio', 'level 9: speaker Up (1 starts, 4 periods)')) {
  $f = AudioFeed $bad
  if ($f.Ok) { throw ('a line without the counters must not parse as a counter set: ' + $bad) }
  if ((FeedGrade $f0 (AudioFeed $bad)).State -ne 'UNKNOWN') { throw 'a missing read must be UNKNOWN, got a verdict' }
}
if ((FeedGrade $null $f1).State -ne 'UNKNOWN') { throw 'a round with no baseline read is UNKNOWN, not a pass' }
Write-Output ('feed rule: ' + $f0.Periods + ' and ' + $f1.Periods + ' parsed, one pass, one starvation fail, three blind reads unknown')
