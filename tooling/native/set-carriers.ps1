# Is the fix a leg is grading even on the board? A leg that measures a driver which never got the code reads as a failed fix,
# which is how a mute that was never carried came back as "the sound bug is again": no set on the unit had the hold in it.
# So this asks the unit, never the build log. Three kinds of read, each of something the driver says about itself:
#   the boot's own console (log show --last boot) for a line printed while the kext loaded,
#   the driver's live property for a line it keeps current,
#   kern.bootargs, because a fix sitting behind a boot argument is not carried by the code alone.
# A fix with no line of its own does not belong in the ledger below, because then nothing can tell its absence from its
# presence; that is the ul49 rule (an arm whose variable never landed scores nothing) turned around onto our own fixes.
# And a read that came back without the thing it was supposed to read grades nothing: READ FAILED, not NOT CARRIED.
#   tooling/native/set-carriers.ps1 [-Tag ul110]            # the board in front of us, right now
#   tooling/native/set-carriers.ps1 -SelfTest               # grade the grader, no board
# Lines are `carrier <id>: PRESENT | NOT ARMED | NOT CARRIED | READ FAILED | UNREACHABLE | <what was read>`, to stdout and to
# logs\<Tag>-carriers.log, which is where tooling/native/acceptance-summary.ps1 reads them from.
param([string]$Board = '192.168.31.98', [int]$SshPort = 2222,
      [string]$Key = 'retained\backups\usb-dev-key\dev2',
      [string]$Tag = 'carriers', [switch]$SelfTest)
$ErrorActionPreference = 'Continue'
Set-Location (Join-Path $PSScriptRoot '..\..')
$UKH = '-oUserKnownHostsFile=' + (Join-Path $env:TEMP 'piano-known-hosts')
$SSH = @('-p', "$SshPort", '-i', $Key, '-o', 'StrictHostKeyChecking=no', $UKH, '-o', 'BatchMode=yes', '-o', 'LogLevel=ERROR', '-o', 'ConnectTimeout=8')
function Board([string]$c) { (((ssh @SSH ('root@' + $Board) $c 2>&1) | Out-String) -replace "`r", '') }

# A remote command that carries double quotes does not survive the trip as an argument: the board's shell re-splits it and the
# grep silently reads nothing, which is indistinguishable from a fix that is not on the unit. A script like that goes through
# stdin instead (`sh -s`), where the quoting is the file's own.
function BoardIn([string]$script) { (((($script | ssh @SSH ('root@' + $Board) 'sh -s' 2>&1)) | Out-String) -replace "`r", '') }

# Did the log we just grepped exist at all? The count of a line the kext prints unconditionally at load is the control: zero or
# missing means the read reached no log, and only a log that demonstrably held the driver can say a fix is absent from it.
function Test-Control([string]$read, [string]$control) {
  if (-not $control) { return $true }
  $m = [regex]::Match($read, 'CONTROL=(\d+)')
  return $m.Success -and ([int]$m.Groups[1].Value -gt 0)
}
$log = 'logs\' + $Tag + '-carriers.log'
function L([string]$m) { $line = (Get-Date -Format 'MM-dd HH:mm:ss') + ' | ' + $m; Add-Content -Path $log -Value $line; $line }

# The fixes the legs are grading, each with the line its driver prints (find), the word that proves the read reached the
# right place (proof), and the argument that arms it. samples are what the self-test grades.
$CARRIERS = @(
  [pscustomobject]@{ id = 'audio-guard-verdict'; how = 'live'; boot_arg = '';
    find = '; guard '; proof = 'piano-audio-live';
    answers = 'a silence after the fullscreen churn says which side it sits on';
    source = 'package/PianoAudio/AudioDsp.cpp liveSummary';
    present = 'piano-audio-live = "level 9, streams 1; guard run, quiet holds 0"';
    absent = 'piano-audio-live = "level 9, streams 1"' },
  [pscustomobject]@{ id = 'audio-charger-hold'; how = 'bootlog'; boot_arg = 'piano-audio-guard-recover=3';
    find = 'charger blip with the channel still up holds the stream'; proof = ''; control = 'PianoAudio';
    answers = 'sound dies after a few fullscreen transitions and only comes back at a restart';
    source = 'package/PianoAudio/AudioDsp.cpp piano_audio_dsp_link';
    present = 'PianoAudio: dsp: a charger blip with the channel still up holds the stream and settles again, 3 time(s) this boot (piano-audio-guard-recover=3)';
    absent = 'PianoAudio: dsp: GPR ports: set 1 (sheng: APM from 0x1)' },
  [pscustomobject]@{ id = 'damage-copies-off'; how = 'bootlog'; boot_arg = 'native-gop-display-damage=0';
    find = 'damage copies off (native-gop-display-damage=0)'; proof = ''; control = 'NativeGopDisplay';
    answers = 'white page controls that only appear once the pointer is on them';
    source = 'package/NativeGopDisplay/NativeGopDisplay.cpp:1063';
    present = 'NativeGopDisplay: damage copies off (native-gop-display-damage=0): every refresh recomposes the frame';
    absent = 'NativeGopDisplay: mode: live 120 Hz' }
)

# Pure, so the host test can drive it: given what the boot was asked to print and what came back, name the state. An
# argument-gated line cannot be absent twice, so the argument is read first and a missing argument is its own state.
function Grade-Carrier($entry, [string]$argsLine, [string]$read, [bool]$up) {
  $find = [string]$entry.find
  if (-not $find) { return [pscustomobject]@{ State = 'LEDGER'; Why = 'the entry names no line for the driver to print, so it cannot be graded' } }
  if (-not $up) { return [pscustomobject]@{ State = 'UNREACHABLE'; Why = 'the board did not answer, so nothing about this boot is known' } }
  $proof = [string]$entry.proof
  if ($proof -and -not $read.Contains($proof)) {
    return [pscustomobject]@{ State = 'READ FAILED'; Why = ('the read came back without ' + $proof + ', so a verdict here would rest on nothing') }
  }
  $arg = [string]$entry.boot_arg
  if ($arg -and -not ($argsLine -match ('(^| )' + [regex]::Escape($arg) + '($| )'))) {
    return [pscustomobject]@{ State = 'NOT ARMED'; Why = ($arg + ' is not in kern.bootargs, so this boot runs without the fix whatever the code says') }
  }
  if ($read.Contains($find)) { return [pscustomobject]@{ State = 'PRESENT'; Why = ('the driver printed ' + $find) } }
  $tail = if ($arg) { $arg + ' is on the line but' } else { 'the property is there and' }
  return [pscustomobject]@{ State = 'NOT CARRIED'; Why = ($tail + ' the read has no ' + $find + ': the code is not in what is running') }
}

if ($SelfTest) {
  $bad = 0
  # The control is what tells an empty log from an absent fix, so the parser is graded with the rest: a counted control passes,
  # a zero count and a missing count both refuse the verdict rather than let it call a fix absent.
  $ctl = @((Test-Control ("CONTROL=7" + "`n" + 'PianoAudio: dsp up') 'PianoAudio'), (Test-Control 'CONTROL=0' 'PianoAudio'), (Test-Control 'log show: command not found' 'PianoAudio'))
  Write-Output ('control read: counted=' + $ctl[0] + ' zero=' + $ctl[1] + ' missing=' + $ctl[2])
  if (-not $ctl[0] -or $ctl[1] -or $ctl[2]) { $bad++ }
  foreach ($e in $CARRIERS) {
    $armedLine = 'smp=1 ' + [string]$e.boot_arg + ' piano-wifi=8'
    $real = ([string]$e.present); if ([string]$e.proof) { $real = 'x ' + [string]$e.proof + ' x ' + $real }
    $empty = if ([string]$e.proof) { '' } else { ([string]$e.absent) }
    $s1 = (Grade-Carrier $e $armedLine $real $true).State
    $s2 = (Grade-Carrier $e $armedLine ([string]$e.absent) $true).State
    $s3 = (Grade-Carrier $e 'smp=1 piano-wifi=8' $real $true).State
    $s4 = (Grade-Carrier $e 'x' '' $false).State
    $s5 = (Grade-Carrier $e $armedLine '' $true).State
    $wantArmed = if ([string]$e.boot_arg) { 'NOT ARMED' } else { 'PRESENT' }
    $wantEmpty = if ([string]$e.proof) { 'READ FAILED' } else { 'NOT CARRIED' }
    Write-Output ($e.id + ': present=' + $s1 + ' absent=' + $s2 + ' unarmed=' + $s3 + ' offline=' + $s4 + ' emptyread=' + $s5)
    if ($s1 -ne 'PRESENT') { $bad++ }
    if ($s2 -ne 'NOT CARRIED') { $bad++ }
    if ($s3 -ne $wantArmed) { $bad++ }
    if ($s4 -ne 'UNREACHABLE') { $bad++ }
    if ($s5 -ne $wantEmpty) { $bad++ }
  }
  if ($bad) { Write-Output ('selftest: FAIL - ' + $bad + ' wrong verdict(s)'); exit 1 }
  Write-Output ('selftest: PASS - ' + $CARRIERS.Count + ' carriers graded, five verdicts each'); exit 0
}

$up = ((Board 'echo UP') -match 'UP')
$argsLine = ''
if ($up) {
  # kern.bootargs is the legacy 1024-byte clip and drops the ADT tail (docs/boot-args-length.md), so an argument armed in the
  # image but past the clip used to read back as NOT ARMED. 0076's kern.piano_bootargs holds the merged line; both views are kept.
  $argsLine = ((Board 'sysctl -n kern.piano_bootargs 2>/dev/null; sysctl -n kern.bootargs 2>/dev/null') -replace '\s+', ' ').Trim()
}
L ('board ' + $Board + ' up=' + $up + '; bootargs ' + $argsLine.Length + ' characters')
foreach ($e in $CARRIERS) {
  $read = ''
  if ($up) {
    $find = [string]$e.find
    if ($e.how -eq 'live') { $read = Board ('ioreg -l -n PianoAudio 2>&1 | grep -a -m1 piano-audio-live') }
    else {
      $control = [string]$e.control
      $ask = 'echo CONTROL=$(log show --style compact --last boot 2>&1 | grep -a -c ' + $control
      $ask += "`n" + ('log show --style compact --last boot --predicate ''eventMessage CONTAINS "' + $find + '"'' 2>&1 | grep -a -m2 "' + $find + '"')
      $read = BoardIn $ask
      if ($control -and -not (Test-Control $read $control)) {
        L ('carrier ' + $e.id + ': READ FAILED | the boot log held no ' + $control + ' line at all, so a grep that misses ' + $find + ' would be grading an empty log, not a missing fix')
        continue
      }
    }
  }
  $v = Grade-Carrier $e $argsLine $read $up
  L ('carrier ' + $e.id + ': ' + $v.State + ' | ' + $v.Why)
}
Write-Output ('carriers read into ' + $log)
exit 0