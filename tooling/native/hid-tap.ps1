# Press the glass without a finger. The panel's own driver can play a scripted frame sequence as if it came off the
# sensor, so the tracker, the gestures and the multitouch path run exactly as for a touch (package/PianoTouch/
# TouchInject.h), which is the only unattended way into a page's own element fullscreen: this WebKit hands out no
# requestFullscreen for a div (docs/results-2026-12-04-a-wkwebview-hands-out-no-requestfullscreen-for-a-div-so-element-fullscreen-needs-the-glass.md),
# so bilibili's fullscreen button has to be pressed where the owner presses it, in Safari.
#
#   tooling/native/hid-tap.ps1 [-X 1600 -Y 1068] [-Fx 0.5 -Fy 0.93] [-HoldMs 90] [-ToX .. -ToY ..] [-Shot] [-Probe]
#
# The script goes to machdep.piano_touch_inject, which the driver only registers when booted with the TEST-ONLY
# piano-touch-inject=1 (package/PianoTouch/PianoTouch.cpp:248, :884) - that is out/persistent/ul106-touchinject.img, and
# this leg refuses everywhere else. Coordinates are panel pixels (kPanelW x kPanelH = 3200 x 2136), which is what a finger
# on the glass is measured in, so they run through this boot's piano-touch-flip like any real contact does: -FlipY says the
# Y axis is flipped and maps a fraction of the picture from the top. -Probe prints the mapping without touching the board.
param([string]$Board = '192.168.31.98', [int]$SshPort = 2222, [string]$Tag = 'hidtap',
      [int]$X = -1, [int]$Y = -1, [double]$Fx = -1, [double]$Fy = -1, [int]$HoldMs = 90,
      [int]$ToX = -1, [int]$ToY = -1, [switch]$FlipY, [switch]$Shot, [switch]$Probe)
$ErrorActionPreference = 'Continue'
Set-Location (Join-Path $PSScriptRoot '..\..')
$KEY = 'retained\backups\usb-dev-key\dev2'
$UKH = Join-Path $env:TEMP 'piano-known-hosts'
$kPanelW = 3200; $kPanelH = 2136
function L([string]$m) { $line = (Get-Date -Format 'HH:mm:ss') + ' | ' + $m; Add-Content -Path "logs\$Tag-hidtap.log" -Value $line; $line }
function Str($b) { ($b | ForEach-Object { "$_" }) -join ' ' }
function Board([string]$c) { (Str (& ssh -n -p $SshPort -i $KEY -o StrictHostKeyChecking=no -o UserKnownHostsFile=$UKH -o BatchMode=yes -o LogLevel=ERROR -o ConnectTimeout=15 -o ServerAliveInterval=5 -o ServerAliveCountMax=3 "root@$Board" $c 2>&1)) }

# A fraction of the picture becomes a panel pixel, and the flip is the driver's, not ours: a contact is read off the
# sensor, so whatever piano-touch-flip does to a finger it does to this. Mapping is printed either way, because a wrong
# guess here shows up as a tap in the wrong place and nothing else.
function Map([double]$fx, [double]$fy) {
  $px = [int][Math]::Round($fx * $kPanelW); $py = [int][Math]::Round($fy * $kPanelH)
  if ($FlipY) { $py = $kPanelH - 1 - $py }
  return @($px, $py)
}
if ($Probe) {
  if ($Fx -lt 0 -or $Fy -lt 0) { $Fx = 0.5; $Fy = 0.5 }
  $m = Map $Fx $Fy
  Write-Output ('probe: fraction ' + $Fx + ',' + $Fy + ' -> panel ' + $m[0] + ',' + $m[1] + ' of ' + $kPanelW + 'x' + $kPanelH + $(if ($FlipY) { ' (Y flipped)' } else { '' }))
  Write-Output ('script: ' + ("{0}:{1},{2} {3}:" -f $HoldMs, $m[0], $m[1], 60))
  exit 0
}
Remove-Item "logs\$Tag-hidtap.log" -ErrorAction SilentlyContinue
$ping = (Board 'echo PING_OK')
if ($ping -notmatch 'PING_OK') { L ('REFUSE: no ssh session on ' + $Board + ' (' + ($ping -replace '\s+', ' ') + ')'); exit 4 }
# The OID is write-only, so presence is proved by writing something the parser must reject: absent answers "unknown oid",
# present answers EINVAL with "script refused" on the console (PianoTouch::injectWrite). Anything else is not this driver.
$oid = (Board 'sysctl -w machdep.piano_touch_inject= 2>&1 | head -1')
L "=== hid-tap $Tag on ${Board}: $HoldMs ms at panel ($X,$Y) ==="
if ($oid -match 'unknown oid|does not exist|not supported') {
  L ('REFUSE: no machdep.piano_touch_inject on this boot (' + ($oid -replace '\s+', ' ') + '). The driver registers it only under the TEST-ONLY piano-touch-inject=1, i.e. out/persistent/ul106-touchinject.img; and a set carrying it is a diagnostic set - daily-checks voids a touch verdict while injection is live.')
  exit 3
}
L ('the injection OID answers: ' + ($oid -replace '\s+', ' '))
# Where the flip puts the picture: the driver says so once per boot on the console, and the tap has to agree with it.
$cons = Get-ChildItem logs\usb-console -Filter '*.log' -Recurse -EA SilentlyContinue | Sort-Object LastWriteTime -Descending | Select-Object -First 1
$flipLine = ''
if ($cons) { $flipLine = ((Select-String -Path $cons.FullName -Pattern 'piano-touch-flip' | Select-Object -Last 1).Line -replace '\s+', ' ') }
L ('this boot flips as: ' + $(if ($flipLine) { $flipLine } else { 'nothing on the newest console log (' + $(if ($cons) { $cons.Name } else { 'no log' }) + ')' }))
if ($X -lt 0 -and $Fx -ge 0) { $m = Map $Fx $Fy; $X = $m[0]; $Y = $m[1]; L ('mapped fraction ' + $Fx + ',' + $Fy + ' to panel ' + $X + ',' + $Y) }
if ($X -lt 0 -or $Y -lt 0 -or $X -ge $kPanelW -or $Y -ge $kPanelH) { L ('REFUSE: panel pixels wanted inside 0..' + ($kPanelW - 1) + ' x 0..' + ($kPanelH - 1) + ', got ' + $X + ',' + $Y); exit 2 }
$script = "{0}:{1},{2} 60:" -f $HoldMs, $X, $Y
if ($ToX -ge 0 -and $ToY -ge 0) {
  # Same contact count in the next segment, so the tracker reads it as one finger moving in a straight line (TouchInject.h).
  $script = "{0}:{1},{2} 500:{3},{4} 60:" -f $HoldMs, $X, $Y, $ToX, $ToY
}
$before = ''
if ($Shot) {
  $before = 'out\shots\' + $Tag + '-before.png'
  Board 'rm -f /Users/Shared/h-b.png; caffeinate -u -t 6 >/dev/null 2>&1; sleep 2; /usr/local/bin/gop-shot /Users/Shared/h-b.png 2>&1 | tail -1' | Out-Null
  (& scp -P $SshPort -i $KEY -o StrictHostKeyChecking=no -o UserKnownHostsFile=$UKH -o BatchMode=yes -o LogLevel=ERROR -o ConnectTimeout=20 "root@${Board}:/Users/Shared/h-b.png" $before 2>&1) | Out-Null
}
$cursor0 = (Board 'test -x /Users/Shared/piano-pointer && /Users/Shared/piano-pointer 2>&1 | head -1 || echo no-pointer')
$tapAt = Get-Date
L ('writing the script: ' + (Board ("sysctl -n machdep.piano_touch_inject 2>/dev/null; sysctl -w machdep.piano_touch_inject=`"$script`" 2>&1 | head -2")))
Start-Sleep -Seconds ([Math]::Max(3, [int](($HoldMs + 700) / 1000)))
$cursor1 = (Board 'test -x /Users/Shared/piano-pointer && /Users/Shared/piano-pointer 2>&1 | head -1 || echo no-pointer')
L ('cursor before: ' + ($cursor0 -replace '\s+', ' '))
L ('cursor after:  ' + ($cursor1 -replace '\s+', ' '))
$played = ''
if ($cons) { $played = ((Get-Content $cons.FullName -Tail 400 -EA SilentlyContinue | Select-String -Pattern 'inject: ' | Select-Object -Last 2) -join ' ;; ' -replace '\s+', ' ') }
L ('the driver says: ' + $(if ($played) { $played } else { 'no inject: line in the newest console log since the write (a resident capture, capture-com.ps1 -Resident, has to be running)' }))
$verdict = 'PENDING'
if ($played -match 'playing') { $verdict = 'PASS' } else { $verdict = 'INCONCLUSIVE (the panel did not confirm it played the script)' }
if ($Shot -and $before -and (Test-Path $before)) {
  $after = 'out\shots\' + $Tag + '-after.png'
  Board 'rm -f /Users/Shared/h-a.png; sleep 1; /usr/local/bin/gop-shot /Users/Shared/h-a.png 2>&1 | tail -1' | Out-Null
  (& scp -P $SshPort -i $KEY -o StrictHostKeyChecking=no -o UserKnownHostsFile=$UKH -o BatchMode=yes -o LogLevel=ERROR -o ConnectTimeout=20 "root@${Board}:/Users/Shared/h-a.png" $after 2>&1) | Out-Null
  L ('what the tap changed on the panel: ' + ((powershell -NoProfile -ExecutionPolicy Bypass -File tooling\native\img-diff-bbox.ps1 $before $after 2>&1) -join ' '))
}
L ('verdict: ' + $verdict + ' (script ' + $script + ', cursor moved: ' + ($cursor0 -ne $cursor1) + ')')
L ('done: ' + $verdict)
Write-Output ('hid-tap ' + $Tag + ': ' + $verdict + ' - log logs\' + $Tag + '-hidtap.log')
