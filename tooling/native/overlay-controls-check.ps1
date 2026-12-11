# Does a page's own chrome survive a playing clip? The owner's bilibili report of 2026-12-04: the white controls
# (play, volume, fullscreen, wide) stay invisible until the pointer is moved onto them, which is what a control bar looks
# like when the layer it belongs to never reaches the panel. This round needs nobody at the glass: it stages the repro
# page, lets it pause itself so the scanout settles (gop-shot refuses a moving one), captures the panel and grades the two
# bars with tooling/native/overlay-pixels.py.
#   tooling/native/overlay-controls-check.ps1 [-Tag overlay01] [-PauseMs 9000] [-GlassOff] [-Board 192.168.31.98]
# -GlassOff is the owner's suggested control: turn the system's translucency off (Reduce Transparency) for the piano
# session, re-shoot, and put the old value back, so "is it the glass effect?" becomes a measured pair instead of a guess.
# -Backdrop answers a narrower question the same way: does backdrop-filter change anything behind the element at all? It
# shoots the page's thin tint pair (#t1 plain, #t2 with blur asked) and then the same paused frame with the fixture hidden,
# and lets tooling/native/backdrop-pixels.py compare the detail each box kept against that reference. A tint keeps detail,
# a blur that works does not, so "the filter did nothing here" stops being an interpretation of identical pixels.
# The pair is only a pair if the setting actually reached the panel, so the round says that in its own line too
# (tooling/native/glass-arm.ps1): two identical frames means the arm never landed, not that the glass is innocent.
param([string]$Board = '192.168.31.98', [int]$SshPort = 2222, [string]$Tag = 'overlay', [int]$PauseMs = 9000,
       [int]$SettleS = 14, [switch]$GlassOff, [switch]$Fullscreen, [switch]$Backdrop, [switch]$Mse, [switch]$Motion, [string]$OutDir = 'out\shots')  # -PauseMs 0 leaves the clip playing, which is the case the owner reports
$ErrorActionPreference = 'Continue'
Set-Location (Join-Path $PSScriptRoot '..\..')
. (Join-Path $PSScriptRoot 'glass-arm.ps1')
$KEY = 'retained\backups\usb-dev-key\dev2'
$UKH = Join-Path $env:TEMP 'piano-known-hosts'
$log = "logs\$Tag-overlay.log"
function L([string]$m) { $line = (Get-Date -Format 'HH:mm:ss') + ' | ' + $m; Add-Content -Path $log -Value $line; $line }
function Str($b) { ($b | ForEach-Object { "$_" }) -join ' ' }
function Board([string]$c) { (Str (& ssh -n -p $SshPort -i $KEY -o StrictHostKeyChecking=no -o UserKnownHostsFile=$UKH -o BatchMode=yes -o LogLevel=ERROR -o ConnectTimeout=15 -o ServerAliveInterval=5 -o ServerAliveCountMax=3 "root@$Board" $c 2>&1)) }
function BoardFile([string]$src, [string]$dst) { (& scp -P $SshPort -i $KEY -o StrictHostKeyChecking=no -o UserKnownHostsFile=$UKH -o BatchMode=yes -o LogLevel=ERROR -o ConnectTimeout=15 $src "root@${Board}:$dst" 2>&1) -join ' ' }
function PullFile([string]$src, [string]$dst) { (& scp -P $SshPort -i $KEY -o StrictHostKeyChecking=no -o UserKnownHostsFile=$UKH -o BatchMode=yes -o LogLevel=ERROR -o ConnectTimeout=20 "root@${Board}:$src" $dst 2>&1) -join ' ' }
function Run([string]$c) { Board $c }


# One staged copy of the fixture per arm, parameters baked into the file. `open -a Safari file:///...?pause=9000&thin=1`
# reaches Safari as the bare path (the query and the fragment are both gone), so every arm of this round used to grade the
# un-asked page: the clip kept playing, gop-shot refused the moving scanout, and the backdrop pair read "0 thin tint boxes".
# A distinct file name per arm also removes the "Safari kept the old tab" failure, because the URL genuinely changes.
# Everything this function logs goes to Out-Null: its return value is handed straight to Safari as the URL, and a
# logged line in front of it made the open command read "The file 03:50:09 does not exist".
function Stage-Arm([string]$name, [string]$params) {
  $html = [IO.File]::ReadAllText((Join-Path (Get-Location) 'tooling\native\assets\video-overlay-repro.html'))
  $i = $html.IndexOf('<script>')
  if ($i -lt 0) { L ("stage " + $name + ": FAIL - the fixture has no <script> to precede") | Out-Null; return '' }
  $baked = $html.Substring(0, $i) + ('<script>window.PIANO_PARAMS="' + $params + '";</script>') + $html.Substring($i)
  $local = Join-Path $env:TEMP ('piano-fixture-' + $name + '.html')
  [IO.File]::WriteAllText($local, $baked, (New-Object Text.UTF8Encoding $false))
  $remote = '/Users/Shared/video-overlay-repro-' + $name + '.html'
  BoardFile $local $remote | Out-Null
  if ((Board ('stat -f%z ' + $remote + ' 2>/dev/null || echo 0')) -notmatch ('^' + (Get-Item $local).Length + '$')) {
    L ('stage ' + $name + ': FAIL - ' + $remote + ' is not the staged ' + (Get-Item $local).Length + ' bytes') | Out-Null
    return ''
  }
  L ('staged ' + $name + ': ' + $remote + ' with ' + $params) | Out-Null
  return 'file://' + $remote
}
New-Item -ItemType Directory -Force -Path $OutDir | Out-Null
Remove-Item $log -ErrorAction SilentlyContinue
L "=== overlay controls check on $Board (pause ${PauseMs} ms, fullscreen: $Fullscreen, glass off: $GlassOff) ==="

. (Join-Path $PSScriptRoot 'board-follow.ps1')
$live = Resolve-LiveBoard $Board $SshPort
if ($live -ne $Board) { L ('board: now at ' + $live + ' (the leg was handed ' + $Board + ')') }
$Board = $live
. (Join-Path $PSScriptRoot 'session-gate.ps1')
$gateRun = if (Get-Command Board -ErrorAction SilentlyContinue) { { param($c) Board $c } } else { { param($c) SH $c } }
if (-not (Test-AquaSession $gateRun { param($m) L $m })) { L 'session: nothing to grade, so the round stops here (exit 6)'; exit 6 }
L ('staged page: ' + (BoardFile 'tooling\native\assets\video-overlay-repro.html' '/Users/Shared/video-overlay-repro.html') + '; ' + (Board 'ls -l /Users/Shared/piano-1080p30.mp4 2>&1 | tail -1'))
if ($Mse) {
  # A browser will not take a whole progressive MP4 in one append, so the streamed arm needs the same clip cut into
  # fragments. Same frames, same codec, only the container shape different - which is the whole point of the arm.
  $frag = Board 'ls -l /Users/Shared/piano-1080p30.m4s 2>&1 | tail -1'
  if ($frag -notmatch '\d{6,}') {
    $frag = (BoardFile 'out\native-tools\piano-1080p30.m4s' '/Users/Shared/piano-1080p30.m4s') + '; ' + (Board 'ls -l /Users/Shared/piano-1080p30.m4s 2>&1 | tail -1')
  }
  L ('mse clip: ' + $frag)
}

# The panel, twice, the same way both times: gop-shot refuses a scanout that is still moving, so this loop is what makes
# "the same page, settled" repeatable enough that a difference between the two shots means something.
function Take-Shot([string]$name, [string]$remote) {
  $local = Join-Path $OutDir ($name + '.png')
  for ($i = 1; $i -le 60; $i++) {
    Board ('rm -f ' + $remote) | Out-Null
    # Not a ternary: these checks run under Windows PowerShell 5.1, where `a ? b : c` is a parse error and cost the whole round
    # before it reached the board (caught 2026-12-12 05:31 on the way to the first frame).
    $motionFlag = ''
    if ($Motion) { $motionFlag = '--motion ' }
    $r = Board ('/usr/local/bin/gop-shot ' + $motionFlag + $remote + ' 2>&1 | tail -1; stat -f%z ' + $remote + ' 2>/dev/null || echo 0')
    if ($r -match '\s([0-9]{6,})\s*$' -and $r -notmatch 'allzero=1') {
      # Every word this function writes to the pipeline is part of its return value, and the callers hand that value straight
      # to python as an argument: a log line that escapes here arrives there as "unrecognized arguments" and the grade is lost.
      L ($name + ': ' + ($r -replace '\s+', ' ')) | Out-Null
      L ($name + ' pulled: ' + (PullFile $remote $local) + '; local size ' + ((Get-Item $local -ErrorAction SilentlyContinue).Length)) | Out-Null
      return $local
    }
    L ($name + ': gop-shot refused attempt ' + $i + ': ' + ($r -replace '\s+', ' ')) | Out-Null
    Start-Sleep -Seconds 1
  }
  return ''
}

$glassBefore = 'unset'
if ($GlassOff) { $glassBefore = GlassPrefRead { param($c) Board $c }; L ('glass: reduceTransparency before is ' + $glassBefore) }

$qs = @()
if ($PauseMs -gt 0) { $qs += 'pause=' + $PauseMs }
if ($Fullscreen) { $qs += 'fullscreen=1' }
$url = Stage-Arm 'base' ($qs -join '&')
if (-not $url) { $url = 'file:///Users/Shared/video-overlay-repro.html' }
L ('opening: ' + (Board ('launchctl asuser 501 sudo -u piano open -a Safari "' + $url + '"') + ' (open returns before Safari paints)'))
Start-Sleep -Seconds ($PauseMs / 1000 + $SettleS)
$shotA = Take-Shot ($Tag + '-overlay') "/Users/Shared/$Tag-overlay.png"
if (-not $shotA) { L 'verdict: FAIL - gop-shot never accepted the scanout, so the panel could not be read this round'; exit 1 }
L (Str (& python 'tooling\native\overlay-pixels.py' $shotA --marker 2>&1))

if ($GlassOff) {
  GlassPrefApply { param($c) Board $c } 1 | ForEach-Object { L $_ }
  Start-Sleep -Seconds 6
  # The arm is applied once the first pause has already run out, so the second shoot has to pause the clip again: the pair of
  # 2026-12-06 01:17 lost its second frame because gop-shot refuses a scanout that is still moving, and an expired ?pause= is
  # exactly a clip that started moving again. Re-opening the same URL is how the other pairs in this file take their frames.
  $url2 = Stage-Arm ($Tag + '-glass') ($qs -join '&')
if (-not $url2) { $url2 = $url }
L ('second arm re-opening: ' + (Board ('launchctl asuser 501 sudo -u piano open -a Safari "' + $url2 + '"')))
  Start-Sleep -Seconds ($PauseMs / 1000 + $SettleS)
  $shotB = Take-Shot ($Tag + '-overlay-glass') "/Users/Shared/$Tag-overlay-glass.png"
  if (-not $shotB) { L ($script:GlassStillText + ': the second arm never produced a frame, so the pair was never taken') }
  else {
    L (GlassLandingLine $glassBefore (GlassPrefRead { param($c) Board $c }) (GlassPixelDiff $shotA $shotB))
    L ('grade of the glass-off arm: ' + (Str (& python 'tooling\native\overlay-pixels.py' $shotB --marker 2>&1)))
  }
  GlassPrefRestore { param($c) Board $c } $glassBefore | ForEach-Object { L $_ }
}
if ($Backdrop) {
  # The same paused instant twice: once with the two thin tints up, once with every fixture layer hidden so the clip is
  # itself the reference. If the clip parks at a different frame the two shots are not comparable, and the tool says so.
  # Each arm's parameter string is parenthesised: inside an array literal the comma binds tighter than +, so an
  # unparenthesised 'pause=' + $PauseMs + '&thin=1' element arrives as the bare "pause=" and the arm is unasked.
  foreach ($arm in @(@('thin', ('pause=' + $PauseMs + '&thin=1')), @('thinref', ('pause=' + $PauseMs + '&bars=0')))) {
    $u = Stage-Arm $arm[0] $arm[1]
    if (-not $u) { $u = 'file:///Users/Shared/video-overlay-repro.html' }
    L ($arm[0] + ' opening: ' + (Board ('launchctl asuser 501 sudo -u piano open -a Safari "' + $u + '"')))
    Start-Sleep -Seconds ($PauseMs / 1000 + $SettleS)
    $p = Take-Shot ($Tag + '-' + $arm[0]) ('/Users/Shared/' + $Tag + '-' + $arm[0] + '.png')
    Set-Variable -Name ($arm[0] + 'Shot') -Value $p
  }
  if ($thinShot -and $thinrefShot) { L (Str (& python 'tooling/native/backdrop-pixels.py' $thinShot $thinrefShot 2>&1)) }
  else { L 'backdrop: UNKNOWN - one of the two shots never came off the panel, so the pair was not taken' }
}
if ($Mse) {
  # Same page, same bars, same paused frame, one thing different: the clip arrives through MediaSource the way a streaming
  # site hands a clip over, instead of through <video src>. A bar that survives the plain file and not the streamed one was
  # never an alpha question, and the round then names the video path instead of the glass.
  $mUrl = Stage-Arm 'mse' ('pause=' + $PauseMs + '&mse=1')
  if (-not $mUrl) { $mUrl = 'file:///Users/Shared/video-overlay-repro.html?pause=' + $PauseMs + '&mse=1' }
  L ('mse opening: ' + (Board ('launchctl asuser 501 sudo -u piano open -a Safari "' + $mUrl + '"') + ' (the fixture again, fed by MediaSource)'))
  Start-Sleep -Seconds ($PauseMs / 1000 + $SettleS + 6)
  $shotM = Take-Shot ($Tag + '-mse') "/Users/Shared/$Tag-mse.png"
  if (-not $shotM) { L 'bars over a streamed clip: UNKNOWN - the panel never settled, so the streamed arm was not taken' }
  else {
    $gPlain = (Str (& python 'tooling\native\overlay-pixels.py' $shotA --marker 2>&1))
    $gMse = (Str (& python 'tooling\native\overlay-pixels.py' $shotM --marker 2>&1))
    $pa = if ($gPlain -match 'red (\d+), green (\d+)') { @([int]$Matches[1], [int]$Matches[2]) } else { @(-1, -1) }
    $ma = if ($gMse -match 'red (\d+), green (\d+)') { @([int]$Matches[1], [int]$Matches[2]) } else { @(-1, -1) }
    if ($pa[0] -lt 0 -or $ma[0] -lt 0) {
      L ('bars over a streamed clip: UNKNOWN - a grade did not parse (plain ' + ($pa -join '/') + ', streamed ' + ($ma -join '/') + ')')
    } else {
      $keep = [math]::Round([double]$ma[0] / [double]$pa[0], 2); $keepB = [math]::Round([double]$ma[1] / [double]$pa[1], 2)
      $word = if ($keep -ge 0.8 -and $keepB -ge 0.8) { 'PASS' } else { 'FAIL' }
      L ('bars over a streamed clip: ' + $word + ' - the plain file put red ' + $pa[0] + ' and green ' + $pa[1] + ' on the panel, MediaSource put red ' + $ma[0] + ' (' + $keep + ') and green ' + $ma[1] + ' (' + $keepB + ')')
    }
  }
}
L ('panel after the round: ' + ((Board 'sysctl -n machdep.piano_dpu_snapshot 2>&1 | head -3') -join ' '))

