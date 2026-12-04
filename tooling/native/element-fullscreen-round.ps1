# The owner's bilibili report, on the page and in the browser where it happened. A page taking the Space for itself is out of
# reach from a window we own (this WebKit hands out no requestFullscreen for a div,
# docs/results-2026-12-04-a-wkwebview-hands-out-no-requestfullscreen-for-a-div-so-element-fullscreen-needs-the-glass.md), so
# the transitions are made by pressing the panel the way a finger would (tooling/native/hid-tap.ps1's script, written to
# machdep.piano_touch_inject) and everything is read off the glass: the DPU's own presentation counter, sampled before the
# press and once a second through the transition it causes, plus machdep.piano_audio_ledger and the amplifier state beside it.
#
#   tooling/native/element-fullscreen-round.ps1 -Url <page> [-Fx 0.5 -Fy 0.9] [-FlipY] [-Toggles 6] [-PeriodMs 6000] [-GlassAB]
#
# A second is coarse next to a 100 ms animation, but a stall that the owner can see is a second with too few presentations,
# and the median across the round is that boot's own refresh. Needs the diagnostic set (piano-touch-inject=1,
# out/persistent/ul106-touchinject.img) and refuses anywhere else. Nothing here makes sound by itself, but the page does:
# keep it inside 09:00-22:00 like every other audio leg.
param([string]$Board = '192.168.31.98', [int]$SshPort = 2222, [string]$Tag = 'efsround',
      [string]$Url = 'https://www.bilibili.com', [double]$Fx = 0.5, [double]$Fy = 0.9, [switch]$FlipY,
      [int]$Toggles = 6, [int]$PeriodMs = 6000, [int]$HoldMs = 90, [int]$SampleS = 8, [switch]$GlassAB, [switch]$GlassOff,
      [string]$OutDir = 'out\shots')
$ErrorActionPreference = 'Continue'
. (Join-Path $PSScriptRoot 'glass-arm.ps1')   # one arm, one shared verdict line
. (Join-Path $PSScriptRoot 'video-path.ps1')   # which decoder the page's video is actually on
Set-Location (Join-Path $PSScriptRoot '..\..')
$KEY = 'retained\backups\usb-dev-key\dev2'
$UKH = Join-Path $env:TEMP 'piano-known-hosts'
$kPanelW = 3200; $kPanelH = 2136
function L([string]$m) { $line = (Get-Date -Format 'HH:mm:ss') + ' | ' + $m; Add-Content -Path "logs\$Tag-efsround.log" -Value $line; $line }
function Str($b) { ($b | ForEach-Object { "$_" }) -join ' ' }
function Board([string]$c) { (Str (& ssh -n -p $SshPort -i $KEY -o StrictHostKeyChecking=no -o UserKnownHostsFile=$UKH -o BatchMode=yes -o LogLevel=ERROR -o ConnectTimeout=15 -o ServerAliveInterval=5 -o ServerAliveCountMax=3 "root@$Board" $c 2>&1)) }
function BoardFile([string]$src, [string]$dst) { (& scp -P $SshPort -i $KEY -o StrictHostKeyChecking=no -o UserKnownHostsFile=$UKH -o BatchMode=yes -o LogLevel=ERROR -o ConnectTimeout=15 $src "root@${Board}:$dst" 2>&1) -join ' ' }
function PullFile([string]$src, [string]$dst) { (& scp -P $SshPort -i $KEY -o StrictHostKeyChecking=no -o UserKnownHostsFile=$UKH -o BatchMode=yes -o LogLevel=ERROR -o ConnectTimeout=20 "root@${Board}:$src" $dst 2>&1) -join ' ' }
function Shown { $s = (Board 'sysctl -n machdep.piano_dpu_snapshot'); if ($s -match 'clean: shown (\d+)') { return [int64]$Matches[1] } return -1 }
function PoolText { ((Board 'sysctl -n machdep.piano_gpu_paged 2>&1 | head -2') -join ' ') -replace '\s+', ' ' }
function LedgerText { (Board 'sysctl -n machdep.piano_audio_ledger 2>&1 | tail -130') }
function Rows([long]$after) { @(((LedgerText) -split '\s+') | Where-Object { $_ -match '^[0-9]+,[0-9]+,' } | Where-Object { [long] ($_ -split ',')[2] -gt $after }) }
function Tap([int]$px, [int]$py) { (Board ("sysctl -w machdep.piano_touch_inject=`"{0}:{1},{2} 60:`" 2>&1 | head -1" -f $HoldMs, $px, $py)) }
if ($GlassAB) {
  # The owner's guess of 2026-12-04 was the glass effect, so it gets an arm and not an opinion: the same presses with Reduce
  # Transparency off and on, and the two rounds' presentation minima compared.
  foreach ($arm in @(@('glasson', $false), @('glassoff', $true))) {
    # A hashtable, because splatting an array of '-Name', value pairs binds positionally: the child would take this script's
    # -Board as its first parameter and the second arm would be a different script run, not the same round with one switch moved.
    $splat = @{ Board = $Board; SshPort = $SshPort; Tag = ($Tag + '-' + $arm[0]); Url = $Url; Fx = $Fx; Fy = $Fy;
                Toggles = $Toggles; PeriodMs = $PeriodMs; SampleS = $SampleS; OutDir = $OutDir }
    if ($FlipY) { $splat.FlipY = $true }
    if ($arm[1]) { $splat.GlassOff = $true }
    & $PSCommandPath @splat | Out-Null
  }
  foreach ($arm in @('glasson', 'glassoff')) {
    $t = 'logs\' + $Tag + '-' + $arm + '-efsround.log'
    if (Test-Path $t) { Write-Output ($arm + ' -> ' + (((Select-String -Path $t -Pattern 'round: ') | Select-Object -Last 1).Line)) }
  }
  exit 0
}
New-Item -ItemType Directory -Force -Path $OutDir | Out-Null
Remove-Item "logs\$Tag-efsround.log" -ErrorAction SilentlyContinue
$ping = (Board 'echo PING_OK')
if ($ping -notmatch 'PING_OK') { Write-Output ('no ssh on ' + $Board); exit 4 }
$oid = (Board 'sysctl -w machdep.piano_touch_inject= 2>&1 | head -1')
L "=== element-fullscreen round $Tag on ${Board}: $Toggles presses at fraction $Fx,$Fy (period $PeriodMs ms, $SampleS s of presentations each) ==="
# Where the console capture stands before the presses, so the decoder verdict below quotes this round and not the boot.
$consDir = 'logs\usb-console'
$roundStart = Get-Date
$consFile = @(Get-ChildItem $consDir -Filter '*.log' -Recurse -EA SilentlyContinue | Sort-Object LastWriteTime -Descending | Select-Object -First 1)
$consMark = if ($consFile.Count) { @{ Path = $consFile[0].FullName; Offset = [long]$consFile[0].Length } } else { $null }
if ($oid -match 'unknown oid|does not exist|not supported') {
  L ('REFUSE: no machdep.piano_touch_inject on this boot (' + $oid + '). This round needs the diagnostic set piano-touch-inject=1 (out/persistent/ul106-touchinject.img); everywhere else a page cannot take the Space from a scripted client at all.')
  exit 3
}
$px = [int][Math]::Round($Fx * $kPanelW); $py = [int][Math]::Round($Fy * $kPanelH)
if ($FlipY) { $py = $kPanelH - 1 - $py }
L ('press point: panel ' + $px + ',' + $py + ' of ' + $kPanelW + 'x' + $kPanelH + $(if ($FlipY) { ' (Y flipped with this boot)' } else { ' (no flip)' }))
$flipLine = ''
$cons = Get-ChildItem logs\usb-console -Filter '*.log' -Recurse -EA SilentlyContinue | Sort-Object LastWriteTime -Descending | Select-Object -First 1
if ($cons) { $flipLine = ((Select-String -Path $cons.FullName -Pattern 'orientation: flip X (0|1), Y (0|1)' | Select-Object -Last 1).Line -replace '\s+', ' ') }
L ('the driver flips as: ' + $(if ($flipLine) { $flipLine } else { 'not on the newest console log; a wrong press point shows up as nothing moving' }))
if ($GlassOff) { $glassBefore = GlassPrefRead { param($c) Board $c }; L ('glass before: ' + $glassBefore); GlassPrefApply { param($c) Board $c } 1 | ForEach-Object { L $_ } }
L ('page: ' + $Url + '; reachable: ' + ((Board ('curl -s -o /dev/null -m 12 -w "%{http_code} in %{time_total}s" "' + $Url + '"')) -join ''))
L ('opening it in Safari: ' + (Board ('launchctl asuser 501 sudo -u piano open -a Safari "' + $Url + '" 2>&1 | tail -1') + '; Safari pid ' + ((Board 'pgrep -x Safari | head -1') -join '')))
Start-Sleep -Seconds 20
$shot0 = Join-Path $OutDir ($Tag + '-before.png')
Board 'rm -f /Users/Shared/e-b.png; caffeinate -u -t 6 >/dev/null 2>&1; sleep 2; /usr/local/bin/gop-shot /Users/Shared/e-b.png 2>&1 | tail -1' | Out-Null
L ('shot before the presses: ' + (PullFile '/Users/Shared/e-b.png' $shot0) + ' bytes=' + ((Board 'stat -f%z /Users/Shared/e-b.png 2>/dev/null') -join ''))
$base = 0; foreach ($tok in ((LedgerText) -split '\s+')) { if ($tok -match '^[0-9]+,[0-9]+,(?<ms>[0-9]+),') { $v = [long] $Matches['ms']; if ($v -gt $base) { $base = $v } } }
L ('audio ledger at: ' + $base + ' ms; pool at the start: ' + (PoolText))
$minima = @(); $verdict = 'PENDING'; $named = $false
$prevShot = $shot0
for ($k = 1; $k -le $Toggles; $k++) {
  $s0 = Shown
  $pressed = Tap $px $py
  $d = @()
  $prev = $s0
  for ($n = 1; $n -le $SampleS; $n++) {
    Start-Sleep -Seconds 1
    $now = Shown
    if ($now -lt 0 -or $prev -lt 0) { $d += '?'; continue }
    $d += ($now - $prev); $prev = $now
  }
  $nums = @($d | Where-Object { $_ -ne '?' } | ForEach-Object { [int64]$_ })
  $med = 0; $mn = 0
  if ($nums.Count) { $med = (($nums | Sort-Object)[[int]($nums.Count / 2)]); $mn = ($nums | Measure-Object -Minimum).Minimum; $minima += $mn }
  L ('press ' + $k + ': panel presentations per second ' + ($d -join ' ') + ' (median ' + $med + ', min ' + $mn + '); the write said: ' + ($pressed -replace '\s+', ' '))
  # Whether the press moved the page at all: entering or leaving real fullscreen always changes Safari's chrome strip, and that
  # needs nothing from the page. A press that changes nothing there is a missed button, not a refused one.
  $shotK = Join-Path $OutDir ($Tag + '-press-' + $k + '.png')
  Board 'rm -f /Users/Shared/e-k.png; /usr/local/bin/gop-shot /Users/Shared/e-k.png 2>&1 | tail -1' | Out-Null
  [void](PullFile '/Users/Shared/e-k.png' $shotK)
  $kb = [int64]((Get-Item $shotK -ErrorAction SilentlyContinue).Length)
  if ($kb -gt 1000 -and (Test-Path $prevShot)) {
    L ('press ' + $k + ' chrome: ' + ((& python 'tooling\native\topband-diff.py' $prevShot $shotK 2>&1) -join ' '))
    $prevShot = $shotK
  } else {
    L ('press ' + $k + ' chrome: no shot to compare (' + $kb + ' bytes read), so nothing here proves the press reached the page')
  }
  $rows = Rows $base
  $st = @($rows | Where-Object { ($_ -split ',')[1] -eq '2' }); $sp = @($rows | Where-Object { ($_ -split ',')[1] -eq '3' })
  if ($sp.Count -gt 0 -and $st.Count -gt 0) {
    $stopMs = [long] ((($sp | Select-Object -Last 1) -split ',')[2]); $startMs = 0
    foreach ($r in $st) { $v = [long] (($r -split ',')[2]); if ($startMs -eq 0 -or $v -lt $startMs) { $startMs = $v } }
    if ($stopMs -gt $startMs) {
      L ('the sound died on press ' + $k + ' (stream started at ' + $startMs + ' ms and stopped at ' + $stopMs + ' ms, both this round): ' + $Url)
      L ('amps at the stop: ' + ((Board 'sysctl -n machdep.piano_audio_spk_state machdep.piano_audio_spk_live machdep.piano_audio_age 2>&1 | head -3') -replace '\s+', ' '))
      L ('the driver at the stop: ' + ((Board 'ioreg -l -n PianoAudio 2>&1 | grep -a piano-audio- | head -4') -replace '\s+', ' '))
      L ('live text: ' + ((Board 'ioreg -l -n PianoAudio 2>&1 | grep -a piano-audio-live') -replace '\s+', ' '))
      L ('guard: ' + (((Board 'log show --style compact --last boot --predicate ''eventMessage CONTAINS \"quiet\"'' 2>&1 | grep -aE \"asks for quiet|quiet over\" | tail -3') -join ' ') -replace '\s+', ' '))
      L ('coreaudiod around the stop: ' + ((Board 'log show --last 2m --style compact --predicate ''process == "coreaudiod"'' 2>&1 | tail -20') -replace '\s+', ' '))
      $verdict = 'FAIL'; break
    }
  }
  if (-not $named) { $named = $true; L ('the press writes the injection script; a refused write is the sign the OID is gated off: ' + ($pressed -replace '\s+',' ')) }
  $left = [int]($PeriodMs / 1000) - $SampleS
  if ($left -gt 0) { Start-Sleep -Seconds $left }
}
if ($verdict -eq 'PENDING') { $verdict = 'PASS' }
L ('pool at the end: ' + (PoolText))
$shot1 = Join-Path $OutDir ($Tag + '-after.png')
Board 'rm -f /Users/Shared/e-a.png; caffeinate -u -t 6 >/dev/null 2>&1; sleep 2; /usr/local/bin/gop-shot /Users/Shared/e-a.png 2>&1 | tail -1' | Out-Null
L ('shot after the presses: ' + (PullFile '/Users/Shared/e-a.png' $shot1) + ' bytes=' + ((Board 'stat -f%z /Users/Shared/e-a.png 2>/dev/null') -join ''))
if ($minima.Count) {
  $worst = ($minima | Measure-Object -Minimum).Minimum
  $allmed = 0; $nums2 = @(); foreach ($m in $minima) { $nums2 += $m }
  L ('round: ' + $minima.Count + ' presses, worst one-second presentation count ' + $worst + ' (a second with nothing new on the panel reads as a low number here; compare the two arms of -GlassAB)')
}
if ($GlassOff) { GlassPrefRestore { param($c) Board $c } $glassBefore | ForEach-Object { L $_ } }
L ('done: ' + $verdict)
Write-Output ('element-fullscreen round ' + $Tag + ': ' + $verdict + ' - log logs\' + $Tag + '-efsround.log')

# Which decoder the page was on while it churned. The kernel offered WebKit AVC only (LT-B5), so a stream the page asks for
# in HEVC declines and lands on VTDecoderXPCService, which is a second possible cause of the same choppiness the display
# path was blamed for. Quoted from the console since the presses started.
$since = @()
if ($consMark -and (Test-Path $consMark.Path)) {
  try {
    $fs = [IO.File]::OpenRead($consMark.Path); $null = $fs.Seek($consMark.Offset, [IO.SeekOrigin]::Begin)
    $sr = New-Object IO.StreamReader($fs); $since = @($sr.ReadToEnd() -split "`n"); $sr.Close(); $fs.Close()
  } catch { L ('the console segment moved under this round: ' + $_.Exception.Message) }
}
foreach ($f in @(Get-ChildItem $consDir -Filter '*.log' -Recurse -EA SilentlyContinue | Where-Object { (-not $consMark -or $_.FullName -ne $consMark.Path) -and $_.LastWriteTime -ge $roundStart })) {
  $since += @(Get-Content $f.FullName -EA SilentlyContinue)
}
$vp = Grade-VideoPath $since
L $vp.Line
