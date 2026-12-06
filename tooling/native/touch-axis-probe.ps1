# Objective touch-axis check: a page whose window title carries the pointer's own coordinates, so the direction is read
# off the title instead of off a person's judgement. Tap near the top edge, run with -Note top; tap near the bottom edge,
# run with -Note bottom. The page reports clientX/clientY as a percentage of the window, so no display geometry is assumed.
#
# -Judge turns the same page into a recorded verdict: tap the TOP edge, then the BOTTOM edge (or LEFT then RIGHT with
# -Axis lr) while it samples, and it decides normal or reversed from the two pointer positions and writes
# logs\touch-axis-<Tag>.json plus logs\touch-axis-latest.json, which is what daily-checks and acceptance-summary read.
param([string]$Key = 'retained\backups\usb-dev-key\dev2', [string]$Board = '169.254.80.2', [string]$Note = 'idle', [switch]$SkipOpen,
      [switch]$Judge, [ValidateSet('ud','lr')][string]$Axis = 'ud', [int]$Seconds = 90, [string]$Tag = 'axis', [int]$GapMs = 2500,
      [ValidateSet('cursor','title')][string]$Via = 'cursor')
$ErrorActionPreference = 'Continue'
Set-Location $PSScriptRoot\..\..
function Str($b) { ($b | ForEach-Object { "$_" }) -join ' ' }
function Board($c) { Str (& ssh -n -p 2222 -i $Key -o StrictHostKeyChecking=no -o UserKnownHostsFile=$env:TEMP\piano-known-hosts -o BatchMode=yes -o LogLevel=ERROR -o ConnectTimeout=10 -o ServerAliveInterval=5 -o ServerAliveCountMax=3 "root@$Board" $c 2>&1) }
$se = '''with timeout of 8 seconds'' -e ''tell application "System Events" to get name of window 1 of process "Safari"'' -e ''end timeout'''
function Stage {
  $html = '<!doctype html><meta charset=utf-8><title>AX start</title><body style="margin:0;font:20px -apple-system"><div id=t style="padding:24px">tap the glass, then re-run the probe</div><script>function upd(e){var px=Math.round(100*e.clientX/innerWidth),py=Math.round(100*e.clientY/innerHeight);document.title="AX x"+px+" y"+py;}addEventListener("mousemove",upd);addEventListener("mousedown",upd);addEventListener("touchmove",upd);addEventListener("touchstart",upd);</script>'
  $tmp = Join-Path $env:TEMP 'piano-axis.html'
  [IO.File]::WriteAllText($tmp, $html)
  # The osascript that reads the window title went through ssh as a quoted one-liner and arrived broken (the quotes around
  # "Safari" were gone, and System Events answered 50:56: syntax error ... plural class name). It is a file on the board now,
  # copied with the same scp as the page, so nothing quotes it.
  $as = Join-Path $env:TEMP 'piano-axis-title.applescript'
  [IO.File]::WriteAllText($as, "with timeout of 8 seconds`ntell application `"System Events`" to get name of window 1 of process `"Safari`"`nend timeout`n")
  $scp = Str (& scp -P 2222 -i $Key -o StrictHostKeyChecking=no -o UserKnownHostsFile=$env:TEMP\piano-known-hosts -o BatchMode=yes -o LogLevel=ERROR -o ConnectTimeout=12 $tmp $as ("root@" + $Board + ":/Users/Shared/") 2>&1)
  if ($LASTEXITCODE -ne 0) { Write-Output ('stage scp failed: ' + $scp) }
  Write-Output ('page staged: ' + (Board 'wc -c /Users/Shared/axis.html /Users/Shared/piano-axis-title.applescript'))
  Write-Output ('opened: ' + (Board 'launchctl asuser 501 open file:///Users/Shared/axis.html'))
  Start-Sleep -Seconds 8
}
function Title { (Board "launchctl asuser 501 osascript /Users/Shared/piano-axis-title.applescript") }
function Parse([string]$t) { if ($t -match 'AX x(-?\d+) y(-?\d+)') { return @{ x = [int]$Matches[1]; y = [int]$Matches[2] } } ; return $null }

if ($Judge) {
  # The glass verdict read off the cursor instead of a window title. The old path asked System Events for Safari's
  # window title, and with no Safari window it answers -1719 ("can't get window 1 of process Safari"), so the row could
  # never be stamped. piano-pointer reads the cursor WindowServer itself moved, which is what the axis question is about.
  # Two phases replace timestamps: the watch output carries no clock, so the two edges are separated by when they were asked for.
  if ($Via -eq 'cursor') {
    $PP = '/Users/Shared/piano-pointer'
    if ((Board "test -x $PP && echo yes") -notmatch 'yes') { $PP = '/usr/local/bin/piano-pointer' }
    if ((Board "test -x $PP && echo yes") -notmatch 'yes') { Write-Output 'touch axis: FAIL - no piano-pointer on the board (copy out/native-tools/piano-pointer to /Users/Shared/)'; exit 3 }
    $e1 = if ($Axis -eq 'ud') { 'TOP' } else { 'LEFT' }
    $e2 = if ($Axis -eq 'ud') { 'BOTTOM' } else { 'RIGHT' }
    $half = [math]::Max(12, [int]($Seconds / 2))
    function PhaseWatch([string]$edge, [int]$secs) {
      Write-Output ('phase: tap near the ' + $edge + ' edge, several times, for ' + $secs + ' s')
      Board "nohup $PP watch $secs > /Users/Shared/axis-watch.txt 2>&1 &" | Out-Null
      Start-Sleep -Seconds ($secs + 3)
      $txt = Board 'cat /Users/Shared/axis-watch.txt'
      $xs = @(); $ys = @()
      foreach ($m in [regex]::Matches($txt, 'move (-?[\d.]+) (-?[\d.]+)')) { $xs += [double]$m.Groups[1].Value; $ys += [double]$m.Groups[2].Value }
      if (-not $ys.Count) { return @{ n = 0; x = 0; y = 0; raw = (($txt -split "`r?`n" | Select-Object -Last 2) -join ' / ') } }
      return @{ n = $ys.Count; x = [int](($xs | Measure-Object -Average).Average); y = [int](($ys | Measure-Object -Average).Average); raw = (($ys | ForEach-Object { [int]$_ }) -join ',') }
    }
    $p1 = PhaseWatch $e1 $half
    Start-Sleep -Milliseconds 1500
    $p2 = PhaseWatch $e2 $half
    $ckey = if ($Axis -eq 'ud') { 'y' } else { 'x' }
    $peaks = @($p1.$ckey, $p2.$ckey)
    $state = 'inconclusive'; $why = ''
    if ($p1.n -eq 0 -or $p2.n -eq 0) { $why = ('the cursor did not move during the ' + $(if ($p1.n -eq 0) { $e1 } else { $e2 }) + ' phase (samples ' + $p1.n + '/' + $p2.n + '); a finger that moves nothing is not a direction: ' + $(if ($p1.n -eq 0) { $p1.raw } else { $p2.raw })) }
    elseif ([math]::Abs($peaks[0] - $peaks[$peaks.Count - 1]) -lt 300) { $why = ('the ' + $e1 + ' phase averaged ' + $peaks[0] + ' px and the ' + $e2 + ' phase ' + $peaks[-1] + ' px along ' + $ckey + ', under the 300 px floor') }
    else {
      $up = ($peaks[0] -lt $peaks[-1])
      $state = if ($up) { 'normal' } else { 'reversed' }
      $why = ('the ' + $e1 + ' taps averaged ' + $peaks[0] + ' px and the ' + $e2 + ' taps ' + $peaks[-1] + ' px along ' + $ckey + ' (samples ' + $p1.n + '/' + $p2.n + ')')
    }
    $cfg = Board "ioreg -l -w 0 | grep -o -e 'piano-touch-flip=[0-9a-z]*' -e 'piano-dpu-flip=[0-9]*' -e 'piano-touch-inject=[0-9a-z]*'"
    $flp = if ($cfg -match 'piano-touch-flip=([0-9a-z]+)') { $Matches[1] } else { 'absent' }
    $dpi = if ($cfg -match 'piano-dpu-flip=([0-9]+)') { $Matches[1] } else { 'absent' }
    $inj = if ($cfg -match 'piano-touch-inject=([0-9a-z]+)') { $Matches[1] } else { 'off' }
    $tst = [regex]::Match((Board 'ioreg -l -w 0 -c PianoTouch'), 'piano-touch-stage" = (\d+)')
    $stage = $(if ($tst.Success) { [long]$tst.Groups[1].Value } else { -1 })
    $bt = Board 'sysctl -n kern.boottime'
    $bsec = if ($bt -match 'sec = (\d+)') { [long]$Matches[1] } else { -1 }
    $rec = [ordered]@{ tag = $Tag; axis = $Axis; at = (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'); board = $Board; method = 'cursor-glass'
                       state = $state; why = $why; taps = $peaks; samples_phase = @($p1.n, $p2.n); pointer = $PP
                       flip = $flp; dpu_flip = $dpi; stage = $stage; inject = $inj; boot = $bsec }
    $json = $rec | ConvertTo-Json -Compress
    $dir = Join-Path (Get-Location) 'logs'
    if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Force -Path $dir | Out-Null }
    [IO.File]::WriteAllText((Join-Path $dir ('touch-axis-' + $Tag + '.json')), $json)
    $live = Join-Path $dir ('touch-axis-' + $Axis + '-live.json')
    $prior = 'inconclusive'
    if (Test-Path $live) { $raw = Get-Content $live -Raw; if ($raw -match '"state":"([a-z]+)"') { $prior = $Matches[1] } }
    if ($state -ne 'inconclusive' -or $prior -eq 'inconclusive') {
      [IO.File]::WriteAllText((Join-Path $dir 'touch-axis-latest.json'), $json)
      [IO.File]::WriteAllText($live, $json)
    } else { Write-Output ('keeping the ' + $prior + ' verdict in touch-axis-' + $Axis + '-live.json; this probe was inconclusive') }
    Write-Output ('pointer phases: ' + $p1.n + '/' + $p2.n + ' samples at ' + ($peaks -join '/') + ' px')
    Write-Output ('touch axis ' + $Axis + ' via cursor-glass: ' + $state.ToUpper() + ' - ' + $why + ' [' + $flp + ' ' + $dpi + ' stage ' + $stage + ' inject ' + $inj + ']')
    exit $(if ($state -eq 'normal') { 0 } elseif ($state -eq 'reversed') { 1 } else { 2 })
  }
  if (-not $SkipOpen) { Stage }
  $first = if ($Axis -eq 'ud') { 'TOP' } else { 'LEFT' }
  $second = if ($Axis -eq 'ud') { 'BOTTOM' } else { 'RIGHT' }
  Write-Output ("tap near the " + $first + " edge, then near the " + $second + " edge; sampling " + $Seconds + " s")
  $samples = New-Object Collections.ArrayList
  $start = Get-Date
  $last = $null; $lastChange = [DateTime]::MinValue
  $end = (Get-Date).AddSeconds($Seconds)
  while ((Get-Date) -lt $end) {
    $p = Parse (Title)
    if ($p) {
      $now = Get-Date
      $moved = (-not $last) -or ($p.x -ne $last.x) -or ($p.y -ne $last.y)
      if ($moved) { [void]$samples.Add([pscustomobject]@{ ms = [int]($now - $start).TotalMilliseconds; x = $p.x; y = $p.y }); $last = $p; $lastChange = $now }
    }
    Start-Sleep -Milliseconds 400
  }
  # Split on silence: the title only moves while a finger is down, so a gap longer than $GapMs is a separate tap.
  $gestures = @(); $run = @()
  foreach ($s in $samples) { if ($run.Count -and ($s.ms - $run[-1].ms) -gt $GapMs) { $gestures += ,$run; $run = @() }; $run += $s }
  if ($run.Count) { $gestures += ,$run }
  $key = if ($Axis -eq 'ud') { 'y' } else { 'x' }
  $peaks = @($gestures | ForEach-Object { [int](($_ | ForEach-Object { $_.$key }) | Measure-Object -Average).Average })
  $state = 'inconclusive'; $why = ''
  if ($gestures.Count -lt 2) { $why = 'only ' + $gestures.Count + ' tap(s) seen; tap both edges inside the window' }
  elseif ([math]::Abs($peaks[0] - $peaks[-1]) -lt 15) { $why = ('the two taps landed ' + [math]::Abs($peaks[0] - $peaks[-1]) + ' points apart, under the 15 point floor') }
  else {
    $up = ($peaks[0] -lt $peaks[-1])
    $state = if ($up) { 'normal' } else { 'reversed' }
    $why = ('the ' + $first + ' tap reported ' + $peaks[0] + '% and the ' + $second + ' tap reported ' + $peaks[-1] + '% of the window along ' + $key)
  }
  # A verdict is worth only what the configuration it was measured under is worth. piano-touch-flip has moved
  # 0 -> 2 -> 0 -> 2 across the install sets, and a normal verdict taken under one value kept satisfying the row under the
  # next, so the record now carries the two knobs that decide where a tap lands plus the stage the driver reached. That is
  # what tells apart the finger going the wrong way from the glass never being read, and both readers below refuse a
  # verdict whose configuration is not the one the board is running now.
  $cfg = Board "ioreg -l -w 0 | grep -o -e 'piano-touch-flip=[0-9a-z]*' -e 'piano-dpu-flip=[0-9]*' -e 'piano-touch-inject=[0-9a-z]*'"
  $flp = if ($cfg -match 'piano-touch-flip=([0-9a-z]+)') { $Matches[1] } else { 'absent' }
  $dpi = if ($cfg -match 'piano-dpu-flip=([0-9]+)') { $Matches[1] } else { 'absent' }
  $inj = if ($cfg -match 'piano-touch-inject=([0-9a-z]+)') { $Matches[1] } else { 'off' }
  $tst = [regex]::Match((Board 'ioreg -l -w 0 -c PianoTouch'), 'piano-touch-stage" = (\d+)')
  $stage = $(if ($tst.Success) { [long]$tst.Groups[1].Value } else { -1 })
  # And which boot the verdict belongs to. The reversed-Y reports came and went between boots that ran identical
  # knob values, so a verdict grades its own boot and nothing else.
  $bt = Board 'sysctl -n kern.boottime'
  $bsec = if ($bt -match 'sec = (\d+)') { [long]$Matches[1] } else { -1 }
  $rec = [ordered]@{ tag = $Tag; axis = $Axis; at = (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'); board = $Board;
                     state = $state; why = $why; taps = $peaks; gestures = $gestures.Count;
                     flip = $flp; dpu_flip = $dpi; stage = $stage; inject = $inj; boot = $bsec;
                     samples = @($samples | ForEach-Object { $_.x.ToString() + ',' + $_.y }) }
  $json = $rec | ConvertTo-Json -Compress
  $dir = Join-Path (Get-Location) 'logs'
  if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Force -Path $dir | Out-Null }
  [IO.File]::WriteAllText((Join-Path $dir ('touch-axis-' + $Tag + '.json')), $json)
  # An inconclusive probe is a failed measurement, not a verdict. It used to overwrite the live file, so a window
  # where the glass was never read could erase the direction a real probe had established (the 00:00 round on
  # ul95fixacc2 replaced the ul92 owner-hand verdicts with empty ones). The per-tag file always records the attempt.
  $live = Join-Path $dir ('touch-axis-' + $Axis + '-live.json')
  $prior = 'inconclusive'
  if (Test-Path $live) { $raw = Get-Content $live -Raw; if ($raw -match '"state":"([a-z]+)"') { $prior = $Matches[1] } }
  if ($state -ne 'inconclusive' -or $prior -eq 'inconclusive') {
    [IO.File]::WriteAllText((Join-Path $dir 'touch-axis-latest.json'), $json)
    [IO.File]::WriteAllText($live, $json)
  } else {
    Write-Output ('keeping the ' + $prior + ' verdict in touch-axis-' + $Axis + '-live.json; this probe was inconclusive')
  }
  Write-Output ('gestures: ' + $gestures.Count + ' ' + ($peaks -join '/'))
  Write-Output ('touch axis ' + $Axis + ': ' + $state.ToUpper() + ' - ' + $why + ' [' + $flp + ' ' + $dpi + ' stage ' + $stage + ' inject ' + $inj + ']')
  exit $(if ($state -eq 'normal') { 0 } elseif ($state -eq 'reversed') { 1 } else { 2 })
}

if (-not $SkipOpen) { Stage }
Write-Output ("title [$Note]: " + (Title))
Write-Output ("pointer [$Note]: " + (Board '/Users/Shared/piano-pointer once'))
