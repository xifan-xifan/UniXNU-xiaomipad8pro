# Does the real page raise its own bar on the panel? The owner's report of 2026-12-04: bilibili's white controls (volume, settings,
# fullscreen, wide) stay invisible until the pointer is moved onto them. Our repro page already answers this for controls we draw
# (pulse-controls-check.ps1: opaque, alpha .55, and alpha .55 + blur all reach the panel, in a window and in real fullscreen), so
# what is left is the path the real page takes: its own element fullscreen, its own SVG icons, the video layer owned by the GPU
# path. This round drives that page with the page's own control and grades the panel.
#
#   tooling/native/control-on-panel-check.ps1 [-Tag ctl01] [-Url <video page>] [-Control volume] [-Fullscreen] [-Cycles 4]
#
# How a phase is known without anyone pressing anything: piano-fs-loop clicks the page with -C, which pauses the clip and raises
# the bar, and the bar hides again on the page's own timer. Both the click and the shot carry the board's own clock (the harness
# prints `epoch=` on every click, the burst prints `date +%s` per shot), so a shot is shown-phase when it lands 1-3 s after the
# latest click and hidden-phase when it lands 5-7 s after it, with the clip parked in between so the video cannot change.
# tooling/native/control-box.py then grades the reported control against its own peers on the same bar, in pixels: a bar that
# arrives without the reported icon is a different bug from a bar that never arrives, and the two need different fixes.
#
# -Fullscreen points the click at the page's own fullscreen button and holds (piano-fs-loop -H), so the differential is taken
# inside element fullscreen, which is where the owner saw the icons missing. Without it the same differential is taken in an
# ordinary window, which is the control condition.
param([string]$Board = '192.168.31.98', [int]$SshPort = 2222, [string]$Tag = 'ctlpanel',
      [string]$Url = 'https://www.bilibili.com/video/BV1GJ411x7h7/', [string]$Control = 'volume',
      [switch]$Fullscreen, [switch]$Motion, [int]$Cycles = 4, [int]$PeriodMs = 8000, [int]$ShotGapMs = 800, [int]$SettleS = 16,
      [int]$LayoutWaitS = 12, [int]$EvalDelayS = 32, [string]$HarnessSha = '', [string]$OutDir = 'out\shots',
      [int]$FlipLossless = -1)
$ErrorActionPreference = 'Continue'
Set-Location (Join-Path $PSScriptRoot '..\..')
if (-not $HarnessSha) { $HarnessSha = (Get-Content 'out\fs-loop\piano-fs-loop.sha256' -EA SilentlyContinue).Trim() }
$KEY = 'retained\backups\usb-dev-key\dev2'
$UKH = Join-Path $env:TEMP 'piano-known-hosts'
$log = "logs\$Tag-ctlpanel.log"
function L([string]$m) { $line = (Get-Date -Format 'HH:mm:ss') + ' | ' + $m; Add-Content -Path $log -Value $line; $line }
function Str($b) { ($b | ForEach-Object { "$_" }) -join ' ' }
function Board([string]$c) { (Str (& ssh -n -p $SshPort -i $KEY -o StrictHostKeyChecking=no -o UserKnownHostsFile=$UKH -o BatchMode=yes -o LogLevel=ERROR -o ConnectTimeout=15 -o ServerAliveInterval=5 -o ServerAliveCountMax=3 "root@$Board" $c 2>&1)) }
function BoardFile([string]$src, [string]$dst) { (& scp -P $SshPort -i $KEY -o StrictHostKeyChecking=no -o UserKnownHostsFile=$UKH -o BatchMode=yes -o LogLevel=ERROR -o ConnectTimeout=15 "$src" "root@${Board}:$dst" 2>&1) -join ' ' }
function PullDir([string]$src, [string]$dst) { (& scp -P $SshPort -i $KEY -o StrictHostKeyChecking=no -o UserKnownHostsFile=$UKH -o BatchMode=yes -o LogLevel=ERROR -o ConnectTimeout=25 "$src" $dst 2>&1) -join ' ' }
New-Item -ItemType Directory -Force -Path $OutDir | Out-Null
Remove-Item $log -ErrorAction SilentlyContinue
$dir = '/Users/Shared/' + $Tag + '-ctl'
# -FlipLossless 0|1 moves the '&BGA' plane-0 flips between PianoDpu and the copier at run time
# (machdep.native_gop_flip_lossless, NativeGopDisplay.cpp:693), so one boot compares a flipped
# frame with a copied one: same page, same shape, same clock, no reflash. The arm is only worth
# its number while the switch is really holding, so the boot's own flip line is read before and
# after the round and the arm names the state it measured.
$flipBefore = 'unset'
# The predicate matches the `log` tool's own argv as much as the driver's line - the invocation of
# `log show ... CONTAINS "swaps flipped"` is itself an event that contains that phrase - so the last
# line of the query is often the query. Keep only the driver's own summary, or the row reads flips=?
# forever and the A/B has no evidence that either arm landed.
function FlipConsole {
  # The driver's own summary is decoded on the retained serial console. The unified log keeps the same
  # line but cannot render its counters (`<decode: mismatch for [%llu] got [STRING public sz:1]>`), so a
  # query there returns a sentence without the numbers the A/B needs. Newest resident file first.
  $files = @(Get-ChildItem 'logs\usb-console\resident\com-*.log' -ErrorAction SilentlyContinue | Sort-Object LastWriteTime -Descending | Select-Object -First 3)
  foreach ($x in $files) {
    $hit = Select-String -Path $x.FullName -Pattern 'flip mode: .*swaps flipped' -ErrorAction SilentlyContinue | Select-Object -Last 1
    if ($hit) { return (($hit.Line -replace '\s+', ' ').Trim()) }
  }
  return ''
}
function FlipLine {
  $c = FlipConsole
  if ($c) { return ($c + ' (source: resident console)') }
  (((Board 'log show --style compact --last boot --predicate ''eventMessage CONTAINS "swaps flipped"'' 2>&1 | grep NativeGopDisplay | tail -1') -replace '\s+', ' ').Trim() + ' (source: unified log, counters undecodable)')
}
# The same two numbers the flip line carries, read from the driver: machdep.native_gop_cursor answers in one short line, while
# the periodic note reaches the capture clipped to its first 304 bytes - which is how the leg printed flips=? twice. A boot whose
# collection predates the counters answers nothing, and the caller falls back to the note.
function FlipCounters {
  $s = ((Board 'sysctl -n machdep.native_gop_cursor 2>&1 | tail -1') -replace '\s+', ' ').Trim()
  $m = [regex]::Match($s, 'flips=(\d+).*copies=(\d+)')
  if (-not $m.Success) { return '' }
  return ('flips=' + $m.Groups[1].Value + ' cursor-copies=' + $m.Groups[2].Value)
}
function Restore-Flip {
  if ($FlipLossless -ge 0 -and $flipBefore -match '^[0-9]+$' -and $flipBefore -ne [string]$FlipLossless) {
    L ('flip arm: put back to ' + ((Board ('sysctl -w machdep.native_gop_flip_lossless=' + $flipBefore + ' 2>&1 | tail -1')) -replace '\s+', ' '))
  }
}
if ($FlipLossless -ge 0) {
  $flipBefore = ((Board 'sysctl -n machdep.native_gop_flip_lossless 2>&1 | tail -1') -replace '\s+', ' ').Trim()
  if ($flipBefore -notmatch '^[0-9]+$') { L ('flip arm: FAIL - machdep.native_gop_flip_lossless is not there (' + $flipBefore + '), so this boot is not in flip mode and the arm would measure nothing'); exit 1 }
  L ('flip arm: machdep.native_gop_flip_lossless was ' + $flipBefore + ', asking for ' + $FlipLossless + ': ' + ((Board ('sysctl -w machdep.native_gop_flip_lossless=' + $FlipLossless + ' 2>&1 | tail -1')) -replace '\s+', ' '))
  L ('flip arm said: ' + ((Board 'log show --style compact --last boot --predicate ''eventMessage CONTAINS "plane-0 flips"'' 2>&1 | tail -1') -replace '\s+', ' '))
  L ('flip counters at the start: ' + (FlipLine))
}
L ('=== control-on-panel ' + $Tag + ' on ' + $Board + ': ' + $Url + ' (control "' + $Control + '", fullscreen ' + $Fullscreen + ', ' + $Cycles + ' cycles every ' + $PeriodMs + ' ms, shot every ' + $ShotGapMs + ' ms) ===')

$have = ((Board '/usr/bin/shasum -a 256 /Users/Shared/piano-fs-loop 2>/dev/null || echo missing') -split ' ')[0]
if ($have -ne $HarnessSha) { L ('deploying the harness (the unit has ' + $have + '): ' + (BoardFile 'out\fs-loop\piano-fs-loop' '/Users/Shared/piano-fs-loop') + '; ' + (Board 'chmod 755 /Users/Shared/piano-fs-loop')) }
L ('staged probe: ' + (BoardFile 'tooling\native\assets\control-rect-probe.js' '/Users/Shared/control-rect-probe.js'))
L ('clearing strays: ' + (Board ('mkdir -p ' + $dir + '; pkill -f ''[p]iano-fs-loop'' 2>/dev/null; sleep 3; echo cleared')))

# The layout pass answers what the round cannot assume: where the page's controls sit, and where the harness's own view sits.
# One writer per file: say() writes -o in append mode *and* stdout, so pointing the shell redirect at the -o path put a second
# offset at 0 and every stdout line rewrote over the lines already landed by the appender - measured on ul240 05:08, where the
# layout file lost its s: view backing and s: eval lines and the round graded a page it had actually read. stderr now
# lands beside it in .out, which is also where a dyld or Objective-C complaint will show up instead of being eaten.
$layoutTxt = Board ("cd /tmp; rm -f /Users/Shared/$Tag-layout.txt /Users/Shared/$Tag-layout.out; launchctl asuser 501 sudo -u piano sh -c 'cd /Users/Shared && (nohup /Users/Shared/piano-fs-loop -o /Users/Shared/$Tag-layout.txt -w ""$Url"" -n 0 -p 100000 -d " + ($EvalDelayS + 70) + " -T $EvalDelayS -E @/Users/Shared/control-rect-probe.js > /Users/Shared/$Tag-layout.out 2>&1 &)'; echo launched")
L ('layout pass: ' + $layoutTxt)
# Poll for the two lines rather than sleeping a fixed amount: this userland spends the first quarter-minute of a GUI process
# inside AppKit waiting for the session (measured on ul240 at 05:17, first beat at 16.9 s and an eval asked for at +2 s landing
# at 17.1 s), so a wait short enough to be quick is also short enough to read a log that has not reached its eval yet.
$layWait = (Get-Date)
$layDeadline = $layWait.AddSeconds($EvalDelayS + 55)
$probeLine = $null; $viewLine = $null
while ((Get-Date) -lt $layDeadline) {
  Start-Sleep -Seconds 4
  $lay = Board "cat /Users/Shared/$Tag-layout.txt 2>/dev/null"
  $probeLine = (($lay -split "`n") | Where-Object { $_ -match 'BAND ' } | Select-Object -Last 1)
  $viewLine = (($lay -split "`n") | Where-Object { $_ -match 'fs: view backing' } | Select-Object -Last 1)
  if ($probeLine -and $viewLine) { break }
}
L ('layout poll: ' + [int]((Get-Date) - $layWait).TotalSeconds + ' s of the ' + ($EvalDelayS + 55) + ' s allowed')
L ('layout: ' + ($probeLine -replace '\s+', ' '))
L ('view:   ' + ($viewLine -replace '\s+', ' '))
if (-not $probeLine -or -not $viewLine) { L 'verdict: FAIL - the layout pass came back without the page controls or without the view line, so nothing can be graded'; Board 'pkill -f ''[p]iano-fs-loop'' 2>/dev/null; echo stopped' | Out-Null; exit 1 }
$viewArgs = ($viewLine -replace '.*fs: view backing ', '') -replace ' at [0-9.]+.*', ''
$btns = @{}
foreach ($m in [regex]::Matches($probeLine, 'BTN (\S+) css=([0-9]+,[0-9]+,[0-9]+x[0-9]+)')) { $btns[$m.Groups[1].Value] = $m.Groups[2].Value }
$clickFrac = ''
if ($probeLine -match 'CLICK ([0-9.]+,[0-9.]+)') { $clickFrac = $Matches[1] }
$name = ($btns.Keys | Where-Object { $_ -match $Control } | Select-Object -First 1)
L ('controls read: ' + ($btns.Keys -join ', ') + '; named "' + $Control + '" as ' + $(if ($name) { $name } else { 'NONE' }) + '; video centre at ' + $clickFrac)
if (-not $name) { L 'bar on the panel: FAIL - the page reported no control matching "' + $Control + '", so this round has nothing to point at'; Board 'pkill -f ''[p]iano-fs-loop'' 2>/dev/null; echo stopped' | Out-Null; exit 1 }
$css = $btns[$name]
$peers = (@($btns.Keys | Where-Object { $_ -ne $name } | ForEach-Object { $btns[$_] }) -join ';')
$target = $clickFrac
if ($Fullscreen) {
  $fsName = ($btns.Keys | Where-Object { $_ -match 'full|web' } | Select-Object -First 1)
  if ($fsName) {
    $p = ($btns[$fsName] -split '[,x]')
    if ($probeLine -match 'VIEW ([0-9]+)x([0-9]+)') {
      $vw = [double]$Matches[1]; $vh = [double]$Matches[2]
      $target = ([Math]::Round(([double]$p[0] + [double]$p[2] / 2) / $vw, 2).ToString([System.Globalization.CultureInfo]::InvariantCulture)) + ',' + ([Math]::Round(([double]$p[1] + [double]$p[3] / 2) / $vh, 2).ToString([System.Globalization.CultureInfo]::InvariantCulture))
      L ('fullscreen arm: the click aims at ' + $fsName + ' at fraction ' + $target)
    }
  } else { L 'fullscreen arm: the page reported no fullscreen button, so this round stays in a window' }
}
# One click is enough inside element fullscreen (-H holds the page there), and it has to land while the burst is still
# shooting, so that arm clicks at 6 s and starts shooting at 3 s; the windowed arm keeps clicking every -PeriodMs so several
# independent shown/hidden pairs come out of one pass.
$period = $PeriodMs
$hold = ''
$launchN = $Cycles + 1
$settle = $SettleS
if ($Fullscreen) { $hold = '-H'; $launchN = 1; $period = 6000; $settle = 3 }
$deadline = [int]($settle + ($Cycles * ($period / 1000.0)) + 90)
# The burst belongs on the unit and it has to be running before the pass clicks. It used to be a blocking ssh call placed
# after the pass started, so the shots began whenever ssh happened to get a session up - 21 s late on a busy board, which is
# after the hold arm's single click at six seconds (ul147-ctlf-0 at 08:50: click at 1796604458, first attempt at +21). Now the
# loop is backgrounded on the unit through a job, the attempts file is named per round (a shared attempts.txt let an earlier
# round's shot-N lines be read as this round's frames), and the pass starts against a burst that is already shooting.
$gap = [Math]::Round($ShotGapMs / 1000.0, 2)
$shots = [int]([Math]::Ceiling(($Cycles * $period / 1000.0) / $gap)) + 4
$attemptsFile = $dir + '/attempts-' + $Tag + '.txt'
$burstOut = Board ('rm -f ' + $dir + '/' + $Tag + '-*.png ' + $attemptsFile + ' ' + $dir + '/attempts.txt; echo cleared-round')
$motionFlag = if ($Motion) { '--motion ' } else { '' }
$remoteBurst = '(caffeinate -u -t ' + [int]($shots * ($gap + 2) + 20) + ' >/dev/null 2>&1 &); for k in $(seq 1 ' + $shots + '); do t=1; while [ $t -le 25 ]; do gs=$(/usr/local/bin/gop-shot ' + $motionFlag + $dir + '/' + $Tag + '-$k.png 2>&1); { [ $? -eq 0 ] && [ "${gs#*allzero=1}" = "$gs" ]; } && break; t=$(($t+1)); sleep 0.1; done; echo shot-$k-' + '$(date +%s) >> ' + $attemptsFile + '; sleep ' + $gap + '; done; cat ' + $attemptsFile + ' '
# The job is a separate process and starts in the user profile, so the relative key path the rest of this script uses has no meaning there`n# (ul149-ctlw at 09:09: "Identity file retained\backups\usb-dev-key\dev2 not accessible", then Permission denied).
$keyAbs = [IO.Path]::GetFullPath((Join-Path (Get-Location) $KEY))
$burstJob = Start-Job -ArgumentList @($Board, $keyAbs, $UKH, $SshPort, $remoteBurst) -ScriptBlock { param($b, $k, $ukh, $port, $cmd) ((& ssh -n -p $port -i $k -o StrictHostKeyChecking=no -o UserKnownHostsFile=$ukh -o BatchMode=yes -o LogLevel=ERROR -o ConnectTimeout=15 -o ServerAliveInterval=5 -o ServerAliveCountMax=6 "root@$b" $cmd 2>&1) -join [char]10) }
Board 'pkill -f ''[p]iano-fs-loop'' 2>/dev/null; sleep 2; echo cleared' | Out-Null
L ('starting the graded pass: ' + (Board ("cd /tmp; rm -f /Users/Shared/$Tag-run.txt /Users/Shared/$Tag-run.out; launchctl asuser 501 sudo -u piano sh -c 'cd /Users/Shared && (nohup /Users/Shared/piano-fs-loop -o /Users/Shared/$Tag-run.txt -w ""$Url"" $hold -n $launchN -p $period -d $deadline -C $target -T 12 -E @/Users/Shared/control-rect-probe.js > /Users/Shared/$Tag-run.out 2>&1 &)'; echo launched")))
Start-Sleep -Seconds $settle
Wait-Job $burstJob -Timeout ([int]($shots * ($gap + 2) + 150)) | Out-Null
$burst = ((Receive-Job $burstJob) -join "`n")
Remove-Job $burstJob -Force -ErrorAction SilentlyContinue

# The burst belongs on the unit: gop-shot is a 20 MB copy per frame and the phase windows are a couple of seconds wide, so
L ('burst: ' + ($burst -replace '\s+', ' '))
# The quotes around tr's arguments do not survive the ssh hop on this bench (2026-12-07 07:13 said
# "usage: tr [-Ccsu] string1 string2" and nothing else), and with no shot- in the burst line the round
# used to grade 0 shots and still report a verdict about the page. A burst that left no attempts
# behind is a broken channel, and it says so here instead of borrowing the page for the blame.
if (-not ($burst -match 'shot-')) { L ('verdict: FAIL - the burst left no attempts on the unit, so no phase window exists to grade: ' + ($burst -replace '\s+', ' ')); exit 1 }
$runTxt = Board "cat /Users/Shared/$Tag-run.txt 2>/dev/null"
Board 'pkill -f ''[p]iano-fs-loop'' 2>/dev/null; echo stopped' | Out-Null
$clicks = @([regex]::Matches($runTxt, 'fs: click issued at [0-9.]+ epoch=([0-9]+)') | ForEach-Object { [long]([math]::Ceiling([long]$_.Groups[1].Value / 1000.0)) })
L ('clicks: ' + $clicks.Count + ' issued; run says: ' + ((($runTxt -split "`n") | Where-Object { $_ -match 'done toggles|element fullscreen|fs: eval' } | Select-Object -Last 2) -join ' ;; '))
L ('pulled: ' + (PullDir ('root@' + $Board + ':' + $dir + '/*.png') $OutDir))
$attempts = ($burst -split 'shot-') | Where-Object { $_ -match '^\d+-(\d+)' } | ForEach-Object { $bits = ($_ -split '-'); [pscustomobject]@{ file = (Join-Path $OutDir ($Tag + '-' + $bits[0] + '.png')); at = [long]$bits[1] } }
$shown = @(); $hidden = @()
foreach ($a in $attempts) {
  if (-not (Test-Path $a.file)) { continue }
  $prev = @($clicks | Where-Object { $_ -le $a.at } | Select-Object -Last 1)
  if (-not $prev) { continue }
  $dt = $a.at - $prev[0]
  if ($dt -ge 1 -and $dt -le 3) { $shown += $a.file }
  # One click per hold round means one bar-raise, so the two windows are the only sampling the round gets. At 2 s a shot
  # a 5-7 s window caught a hidden frame about as often as it missed one (ul145b-ctlf-1 at 07:52: 1 shown, 0 hidden of 34),
  # and the bar is long gone by 5 s, so the hidden side is what can be widened honestly.
  # Anything twelve seconds past the pointer event is the bar put away: it hides about three seconds after the last
# activity, and a hold round only gets one click, so a bounded window is a coin toss - ul145c-ctlf-1 at 08:02 had its
# click at epoch 1796601595 and then nothing but dt=29 and dt=57-and-up shots, because gop-shot stalls for tens of
# seconds across the transition. A late frame that still shows the bar only ever pushes the verdict toward FAIL.
  # Twelve seconds was too tight for the windowed arm and fine for nothing: that arm clicks every eight seconds, so a shot
  # is never twelve seconds from its preceding click and the hidden side came back empty (ul146-ctlw 08:24: 11 shown, 0
  # hidden of 44). Five seconds after the last pointer event is the bar put away, and with one click the shots simply run
  # on past it, so the window is open-ended. The 5-7 bound was the original miss (ul145c-ctlf-1: click at 1796601595 and
  # then dt=29 and dt=57 only, because gop-shot stalls for tens of seconds across a transition).
  elseif ($dt -ge 5) { $hidden += $a.file }
}
L ('phases: ' + $shown.Count + ' shown shot(s), ' + $hidden.Count + ' hidden shot(s) of ' + $attempts.Count + ' taken')
if ($shown.Count -lt 1 -or $hidden.Count -lt 1) { L ('phase census: clicks at ' + (($clicks | Select-Object -First 6) -join ',') + '; attempts span ' + ((($attempts | ForEach-Object { $_.at } | Measure-Object -Minimum -Maximum | ForEach-Object { '' + $_.Minimum + '-' + $_.Maximum }) -join '') + ' (click epochs and shot epochs are both wall seconds)')) }
Restore-Flip
if ($shown.Count -lt 1 -or $hidden.Count -lt 1) { L 'verdict: FAIL - the burst did not cover both phases, so the panel cannot be graded this round'; exit 1 }
# The boxes have to come from the same pass as the shots. bilibili reflows its player between the two passes (a trial
# popup, a resize, the 16:9 letterbox settling at a different height), and a box carried over from the older layout
# lands beside the bar: there it grades a patch of page that cannot move, so the control reads as missing while its
# neighbours, which happen to sit over the moving video, read as arriving. That is what produced the first FAIL.
$geoLine = (($runTxt -split "`n") | Where-Object { $_ -match 'BTN \S+ css=' } | Sort-Object { ([regex]::Matches($_, 'BTN \S+ css=')).Count } -Descending | Select-Object -First 1)
$geoView = (($runTxt -split "`n") | Where-Object { $_ -match 'fs: view backing' } | Select-Object -Last 1)
if ($geoLine -and $geoView -and $geoLine.Contains($name)) {
  $btns2 = @{}
  foreach ($m in [regex]::Matches($geoLine, 'BTN (\S+) css=([0-9]+,[0-9]+,[0-9]+x[0-9]+)')) { $btns2[$m.Groups[1].Value] = $m.Groups[2].Value }
  if ($btns2.ContainsKey($name)) {
    if ($btns2[$name] -ne $css) { L ('geometry: the graded pass reflowed the page: ' + $name + ' ' + $css + ' -> ' + $btns2[$name] + ' among ' + $btns2.Count + ' controls') }
    $css = $btns2[$name]
    $peers = (@($btns2.Keys | Where-Object { $_ -ne $name } | ForEach-Object { $btns2[$_] }) -join ';')
    $viewArgs = ($geoView -replace '.*fs: view backing ', '') -replace ' at [0-9.]+.*', ''
  }
} else {
  L 'geometry: the graded pass never reported the named control, so the layout-pass boxes stand and a reflow would show as a control that does not move'
}
$grade = Str (& python 'tooling\native\control-box.py' '--view' $viewArgs '--css' $css '--peers' $peers '--shown' ($shown | Select-Object -First 4) '--hidden' ($hidden | Select-Object -First 4) 2>&1)
L ('control box: ' + $name + ' css ' + $css + '; peers ' + (@($peers -split ';').Count) + ' box(es)')
foreach ($ln in ($grade -split "`n")) { if ($ln.Trim()) { L ('  ' + $ln) } }
$state = 'UNKNOWN'
if ($grade -match 'verdict: PASS') { $state = 'PASS' } elseif ($grade -match 'verdict: FAIL') { $state = 'FAIL' }
$where = 'a windowed page'
if ($Fullscreen) { $where = 'element fullscreen' }
if ($FlipLossless -ge 0) { L ('flip counters at the end: ' + (FlipLine)) }
$flipSysctl = FlipCounters
if ($flipSysctl) { L ('flip sysctl at the end: ' + $flipSysctl) }
Restore-Flip
L ('bar on the panel: ' + $state + ' - ' + $name + ' graded over ' + $where)
L '=== control-on-panel done ==='
if ($grade -match 'verdict: PASS') { exit 0 }
exit 1
