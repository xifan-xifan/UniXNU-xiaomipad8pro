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
      [string]$Tag = 'carriers', [string]$ConsoleLog = '', [switch]$SelfTest)
. (Join-Path $PSScriptRoot 'board-up.ps1')
$ErrorActionPreference = 'Continue'
Set-Location (Join-Path $PSScriptRoot '..\..')
# Each ssh option is spelled out rather than splatted from an array: with a redirected stdin the joined
# `-oUserKnownHostsFile=<path>` element reaches ssh as `-o UserKnownHostsFile` with no value, and every read through it then
# dies with "no argument after keyword" while looking like a board that says nothing.
$KH = Join-Path $env:TEMP 'piano-known-hosts'
function Board([string]$c) { (((ssh -p $SshPort -i $Key -o StrictHostKeyChecking=no -o UserKnownHostsFile=$KH -o BatchMode=yes -o LogLevel=ERROR -o ConnectTimeout=8 ('root@' + $Board) $c 2>&1) | Out-String) -replace "`r", '') }

# A remote command that carries double quotes does not survive the trip as an argument: the board's shell re-splits it and the
# grep silently reads nothing, which is indistinguishable from a fix that is not on the unit. A script like that goes through
# stdin instead (`sh -s`), where the quoting is the file's own.
function BoardIn([string]$script) { (((((($script -replace "`r", '')) | ssh -p $SshPort -i $Key -o StrictHostKeyChecking=no -o UserKnownHostsFile=$KH -o BatchMode=yes -o LogLevel=ERROR -o ConnectTimeout=8 ('root@' + $Board) 'sh -s' 2>&1)) | Out-String) -replace "`r", '') }

# Did the log we just grepped exist at all? The count of a line the kext prints unconditionally at load is the control: zero or
# missing means the read reached no log, and only a log that demonstrably held the driver can say a fix is absent from it.
# Build the two lines the board runs for a boot-log carrier. The predicate is `'eventMessage CONTAINS "<line>"'`, so the text is
# assembled from named quote characters: the same sentence written with PowerShell quote-doubling produced a predicate whose
# shell quote never closed, and `sh` answered with a syntax error instead of a log - which the control line then called an
# empty boot log, the one thing the control exists to refuse.
function New-BootLogAsk([string]$control, [string]$find) {
  $q = [char]39      # the single quotes that wrap the predicate
  $d = [char]34      # the double quotes the predicate itself needs
  $what = if ($control) { $control } else { 'Piano' }
  $ask = 'echo CONTROL=$(log show --style compact --last boot 2>&1 | grep -a -c ' + $what + ')'
  $ask += [char]10 + 'log show --style compact --last boot --predicate ' + $q + 'eventMessage CONTAINS ' + $d + $find + $d + $q + ' 2>&1 | grep -a -m2 ' + $d + $find + $d
  return $ask
}

# The PC's own capture of the boot console is the boot log that matters here: it holds exactly the boot the cable was open for,
# while the board's `log show --last boot` mixes in entries from earlier boots (the clock jumps on every RTC change) and its
# CONTAINS predicate answers nothing for some phrases. With a capture, grade from it; without one, ask the board.
# Reading the PC's own capture of the boot console has to work while the capture is still being written, because the resident
# capture (tooling/native/capture-com.ps1 -Resident under its supervisor) is the file a caller names, and it holds the file open
# for the whole boot. ReadAllText asks for a share the writer does not grant and throws, which is how every boot-log carrier on
# the ul113 boot read NOT ARMED against a driver line the same console had printed.
function Get-CaptureText([string]$path) {
  if (-not $path -or -not (Test-Path $path)) { return '' }
  # Ask for a share that matches what the capture's own writer declared. ReadAllText opens with share=Read, which refuses a file
  # whose writer still holds Write: measured on the live capture, ReadAllText and Open(share=Read) both say "used by another
  # process" while Open(access=Read, share=ReadWrite) returns the whole 1.5 MB boot. Retry in case the supervisor is mid-rotation.
  for ($try = 0; $try -lt 10; $try++) {
    try {
      $fs = [IO.File]::Open($path, [IO.FileMode]::Open, [IO.FileAccess]::Read, [IO.FileShare]::ReadWrite)
      try { $sr = New-Object IO.StreamReader($fs, [Text.Encoding]::UTF8); return $sr.ReadToEnd() } finally { $fs.Dispose() }
    } catch { Start-Sleep -Milliseconds 300 }
  }
  return ''
}

function Get-ConsoleRead([string]$text, [string]$find, [string]$control) {
  if (-not $text) { return '' }
  if ($control -and -not $text.Contains($control)) { return '' }
  $hits = @()
  foreach ($line in ($text -split "`n")) {
    if ($line.Contains($find)) { $hits += $line.Trim() }
    if ($hits.Count -ge 2) { break }
  }
  return ($hits -join "`n")
}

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
  [pscustomobject]@{ id = 'late-stop-run'; how = 'bootlog'; boot_arg = '';
    find = 'late stops back to back'; proof = ''; control = 'PianoAudio';
    answers = 'sound that dies after a few fullscreen transitions and only returns at a restart: which rule this boot actually runs';
    source = 'package/PianoAudio/AudioDsp.cpp piano_audio_dsp_link';
    present = 'PianoAudio: dsp: the live path closes the speaker on 3 late stops back to back, not on 3 spread over the boot (AUDIO_LIVE_LATE_STOPS); a stream that reaches health ends the run';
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
function Grade-Carrier($entry, [string]$argsLine, [string]$read, [bool]$up, [int]$argViewChars = 0, [int]$clipChars = 1015, [bool]$WholeView = $false) {
  $find = [string]$entry.find
  if (-not $find) { return [pscustomobject]@{ State = 'LEDGER'; Why = 'the entry names no line for the driver to print, so it cannot be graded' } }
  if (-not $up) { return [pscustomobject]@{ State = 'UNREACHABLE'; Why = 'the board did not answer, so nothing about this boot is known' } }
  $proof = [string]$entry.proof
  if ($proof -and -not $read.Contains($proof)) {
    return [pscustomobject]@{ State = 'READ FAILED'; Why = ('the read came back without ' + $proof + ', so a verdict here would rest on nothing') }
  }
  # The argument view is kern.bootargs, and this kernel has no merged view (kern.piano_bootargs is no such oid), so an argument
  # carried in the ADT tail is invisible there. A driver that prints the argument on its own line is better evidence than the
  # sysctl, so the line can arm the entry too; only when neither names it is the boot running without the fix.
  $arg = [string]$entry.boot_arg
  if ($arg -and -not ($argsLine -match ('(^| )' + [regex]::Escape($arg) + '($| )')) -and -not $read.Contains($arg)) {
    # A full view is a clip, not a short answer. kern.bootargs is the legacy 1024-byte field and drops the ADT tail
    # (docs/boot-args-length.md), so an argument past byte 1023 is missing from the view whether or not this boot has it.
    # Absence in a clipped view proves nothing, and calling it NOT ARMED grades a fix the image carries as a fix that was
    # never asked for. Say what was recorded, which is nothing, and name what would settle it.
    if ((-not $WholeView) -and $argViewChars -ge $clipChars) {
      return [pscustomobject]@{ State = 'NOT RECORDED'; Why = ($arg + ' cannot be seen in a boot-argument view ' + $argViewChars + ' characters long, which is the clip: the argument may sit past it, and no driver line named it either, so this boot is unproven rather than unfixed (the boot console capture, or the driver printing the argument, settles it)') }
    }
    return [pscustomobject]@{ State = 'NOT ARMED'; Why = ($arg + ' is in neither the boot-argument view nor the line the driver printed, so this boot runs without the fix whatever the code says') }
  }
  if ($read.Contains($find)) { return [pscustomobject]@{ State = 'PRESENT'; Why = ('the driver printed ' + $find) } }
  $tail = if ($arg) { $arg + ' is on the line but' } else { 'the property is there and' }
  return [pscustomobject]@{ State = 'NOT CARRIED'; Why = ($tail + ' the read has no ' + $find + ': the code is not in what is running') }
}

if ($SelfTest) {
  $bad = 0
  # The control is what tells an empty log from an absent fix, so the parser is graded with the rest: a counted control passes,
  # a zero count and a missing count both refuse the verdict rather than let it call a fix absent.
  # The capture reader decides a PRESENT without the board ever being asked, so it is graded with the rest: the driver must be
  # in the capture at all (control), and the driver line must then be found in it.
  $capHit = (Get-ConsoleRead ("PianoAudio: a" + "`n" + 'PianoAudio: dsp: a charger blip holds the stream' + "`n") 'charger blip holds the stream' 'PianoAudio')
  $capNoLine = (Get-ConsoleRead 'PianoAudio: other line' 'charger blip holds the stream' 'PianoAudio')
  $capNoCtl = (Get-ConsoleRead 'SomeOther: charger blip holds the stream' 'charger blip holds the stream' 'PianoAudio')
  Write-Output ('console read: hit=' + ($capHit.Contains('charger blip')) + ' noline=' + ($capNoLine.Length -eq 0) + ' nocontrol=' + ($capNoCtl.Length -eq 0))
  if (-not $capHit.Contains('charger blip') -or [bool]$capNoLine -or [bool]$capNoCtl) { $bad++ }
  $ctl = @((Test-Control ("CONTROL=7" + "`n" + 'PianoAudio: dsp up') 'PianoAudio'), (Test-Control 'CONTROL=0' 'PianoAudio'), (Test-Control 'log show: command not found' 'PianoAudio'))
  # The predicate carries the whole boot-log read, so its quoting is graded here: two single quotes wrapping one predicate,
  # four double quotes, and the driver line inside them. An unbalanced ask reaches sh as a syntax error and reads as no log.
  $ask = (New-BootLogAsk 'PianoAudio' 'a charger blip holds the stream')
  $single = ([regex]::Matches($ask, [string][char]39)).Count
  $double = ([regex]::Matches($ask, [string][char]34)).Count
  $wrapped = $ask.Contains([string][char]39 + 'eventMessage CONTAINS ' + [string][char]34 + 'a charger blip holds the stream' + [string][char]34 + [string][char]39)
  $lines = ($ask -split [char]10).Count
  Write-Output ('boot-log ask: singles=' + $single + ' doubles=' + $double + ' wrapped=' + $wrapped + ' lines=' + $lines)
  $open = ([regex]::Matches($ask, '\(')).Count
  $close = ([regex]::Matches($ask, '\)')).Count
  Write-Output ('boot-log ask: parens=' + $open + '/' + $close)
  if ($open -ne $close) { $bad++ }
  if ($single -ne 2 -or $double -ne 4 -or -not $wrapped -or $lines -ne 2) { $bad++ }
  Write-Output ('control read: counted=' + $ctl[0] + ' zero=' + $ctl[1] + ' missing=' + $ctl[2])
  if (-not $ctl[0] -or $ctl[1] -or $ctl[2]) { $bad++ }
  foreach ($e in $CARRIERS) {
    $armedLine = 'smp=1 ' + [string]$e.boot_arg + ' piano-wifi=8'
    $real = ([string]$e.present); if ([string]$e.proof) { $real = 'x ' + [string]$e.proof + ' x ' + $real }
    $empty = if ([string]$e.proof) { '' } else { ([string]$e.absent) }
    $s1 = (Grade-Carrier $e $armedLine $real $true).State
    $s2 = (Grade-Carrier $e $armedLine ([string]$e.absent) $true).State
    # The unarmed case has to be read without the argument in either place: a line that prints its own argument is the
    # stronger proof, so the argument view alone no longer decides it (docs/boot-args-length.md: no merged view on this kernel).
    $s3read = if ([string]$e.boot_arg) { ([string]$e.present) -replace [regex]::Escape([string]$e.boot_arg), 'the argument' } else { $real }
    $s3 = (Grade-Carrier $e 'smp=1 piano-wifi=8' $s3read $true).State
    $s4 = (Grade-Carrier $e 'x' '' $false).State
    $s5 = (Grade-Carrier $e $armedLine '' $true).State
    # A line that names its own argument arms the entry even when the boot-argument view is the truncated one.
    $s6 = (Grade-Carrier $e '' $real $true).State
    # A clipped argument view cannot say NOT ARMED: the argument may be past the 1024-byte field. The same read against a
    # short view still has to, or the clip becomes an excuse that grades every missing fix as merely unrecorded.
    $noLine = ([string]$e.absent); if ([string]$e.proof) { $noLine = 'x ' + [string]$e.proof + ' x ' + $noLine }
    $s7 = (Grade-Carrier $e '' $noLine $true 1021).State
    $s8 = (Grade-Carrier $e '' $noLine $true 200).State
    # A whole view (the sysctl line stitched with the device tree tail) may say NOT ARMED at any length: nothing sits past
    # its end, so an argument missing from it really is not in force this boot.
    $s9 = (Grade-Carrier $e '' $noLine $true 1717 -WholeView $true).State
    $wantClip = if ([string]$e.boot_arg) { 'NOT RECORDED' } else { 'NOT CARRIED' }
    $wantShort = if ([string]$e.boot_arg) { 'NOT ARMED' } else { 'NOT CARRIED' }
    $wantArmed = if ([string]$e.boot_arg) { 'NOT ARMED' } else { 'PRESENT' }
    $wantEmpty = if ([string]$e.proof) { 'READ FAILED' } else { 'NOT CARRIED' }
    Write-Output ($e.id + ': present=' + $s1 + ' absent=' + $s2 + ' unarmed=' + $s3 + ' offline=' + $s4 + ' emptyread=' + $s5 + ' armed-by-line=' + $s6 + ' clipped=' + $s7 + ' shortview=' + $s8)
    if ($s1 -ne 'PRESENT') { $bad++ }
    if ($s2 -ne 'NOT CARRIED') { $bad++ }
    if ($s3 -ne $wantArmed) { $bad++ }
    if ($s4 -ne 'UNREACHABLE') { $bad++ }
    if ($s5 -ne $wantEmpty) { $bad++ }
    if ($s6 -ne 'PRESENT') { $bad++ }
    if ($s7 -ne $wantClip) { $bad++ }
    if ($s8 -ne $wantShort) { $bad++ }
    Write-Output ('whole=' + $s9)
    if ($s9 -ne $wantShort) { $bad++ }
  }
  if ($bad) { Write-Output ('selftest: FAIL - ' + $bad + ' wrong verdict(s)'); exit 1 }
  Write-Output ('selftest: PASS - ' + $CARRIERS.Count + ' carriers graded, nine verdicts each'); exit 0
}

$ConsoleFile = ''
if ($ConsoleLog) {
  if (-not (Test-Path $ConsoleLog)) { L ('no capture at ' + $ConsoleLog + ': the boot-log carriers will be asked of the board instead'); }
  else { $ConsoleFile = (Get-CaptureText $ConsoleLog) -replace "`r", '' ; L ('console capture ' + $ConsoleLog + ' read: ' + $ConsoleFile.Length + ' characters' + $(if ($ConsoleFile.Length -eq 0) { ' - the file is there and nothing could be read from it' } else { '' })) }
}
# -match over an array hands back the matching lines rather than a yes/no, so on an unreachable board - whose Board call
# comes back with ssh's own error lines - $up was an array and every carrier row died inside the [bool] binding instead
# of reading UNREACHABLE (the ul182acc pass of 2026-12-08 18:01, handed the dead address the suite had recorded at
# 16:55). Ask for a count, so an offline boot stays a verdict rather than becoming an exception.
. (Join-Path $PSScriptRoot 'board-follow.ps1')
$live = Resolve-LiveBoard $Board $SshPort
if ($live -ne $Board) { L ('board: now at ' + $live + ' (the leg was handed ' + $Board + ')') }
$Board = $live
$upRaw = @(Board $script:UpMarkerAsk)
$up = @($upRaw | Where-Object { "$_" -match $script:UpPattern }).Count -gt 0
$argsLine = ''
$argsWhole = $false   # the offline path never reaches the assignment inside if ($up), and $null will not bind to [bool]
if ($up) {
  # kern.bootargs is the legacy 1024-byte clip and drops the ADT tail (docs/boot-args-length.md), so an argument armed in the
  # image but past the clip used to read back as NOT ARMED. 0076's kern.piano_bootargs holds the merged line; both views are kept.
  # The device tree keeps the ADT tail whole under /chosen/piano-boot-args-<profile>, so stitch it onto the sysctl view and
  # grade the argument gates on the line the board actually runs. This is board-window-suite's Ask-Args read: the set's own
  # identity and an argument-gated carrier are judged on one view, not one whole and one clipped.
  $argsLine = ''
  $argsWhole = $false
  $rawTail = Board 'ioreg -l -w 0 | grep -m1 piano-boot-args'
  $tail = ([regex]::Match($rawTail, '<"([^""]*)">')).Groups[1].Value.Trim()
  if ($tail) {
    $mark = $tail.Substring(0, [Math]::Min(48, $tail.Length))
    $at = $argsLine.IndexOf($mark)
    $argsLine = $(if ($at -lt 0) { ($argsLine + ' ' + $tail) } else { ($argsLine.Substring(0, $at).TrimEnd() + ' ' + $tail) })
    $argsWhole = $true
  }
  $argsLine = ($argsLine -replace '\s+', ' ').Trim()
}
L ('board ' + $Board + ' up=' + $up + '; bootargs ' + $argsLine.Length + ' characters')
$states = @()   # what this invocation actually read; the exit code below is only honest with it, so it has to
                 # outlive the loop: with the reset inside, the last carrier alone decides whether the pass says
                 # "measured nothing about this boot"
foreach ($e in $CARRIERS) {
  $read = ''
  if ($up) {
    $find = [string]$e.find
    if ($e.how -eq 'live') { $read = Board ('ioreg -l -n PianoAudio 2>&1 | grep -a -m1 piano-audio-live') }
    else {
      $control = [string]$e.control
      # Two sources, one shape of answer: the capture if we have this boot's capture, the board's own log store otherwise. A
      # source that does not hold the driver at all grades READ FAILED; a source that holds the driver but not the line is the
      # ledger's business, and says the fix is not in what is running.
      if ($ConsoleFile) {
        if ($control -and -not $ConsoleFile.Contains($control)) {
          L ('carrier ' + $e.id + ': READ FAILED | the capture of this boot holds no ' + $control + ' line, so it says nothing about that driver')
          continue
        }
        $read = Get-ConsoleRead $ConsoleFile ([string]$e.find) $control
      }
      else {
        $read = BoardIn (New-BootLogAsk $control $find)
        if ($control -and -not (Test-Control $read $control)) {
          $said = ($read -replace '\s+', ' ').Trim()
          if ($said.Length -gt 180) { $said = ($said.Substring(0, 180) + '...') }
          L ('carrier ' + $e.id + ': READ FAILED | the boot log held no ' + $control + ' line at all, so a grep that misses ' + $find + ' would be grading an empty log, not a missing fix')
          L ('  the read said: ' + $said)
          continue
        }
      }
    }
  }
  $v = Grade-Carrier $e $argsLine $read $up $argsLine.Length -WholeView $argsWhole
  L ('carrier ' + $e.id + ': ' + $v.State + ' | ' + $v.Why)
  $states += $v.State
}
Write-Output ('carriers read into ' + $log)
if ($states.Count -and -not ($states | Where-Object { $_ -ne 'UNREACHABLE' })) {
  Write-Output ('exit 3: all ' + $states.Count + ' carriers read UNREACHABLE, so this pass measured nothing about this boot')
  exit 3
}
exit 0
