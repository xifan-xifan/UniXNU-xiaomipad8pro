# Does the Turnip framebuffer-fetch flush have anything to do with the content a translucent panel loses?
#
# The owner's report of 2026-12-06: the desktop's translucent calendar shows its plate and its day grid but no day numbers
# (out/shots/glass-1206-1415.png, measured by tooling/native/widget-ink.py), and bilibili's control bar stays invisible until
# the pointer forces a hover state. Turnip 0007 is the mechanism that already exists for that class of draw: a draw whose
# fragment shader reads an input attachment of its own subpass - what Core Animation's glass, backdrop and vibrancy draws do -
# first cleans the CCU, invalidates UCHE and waits for the earlier draws' writes, but only where the plugin recognises the
# feedback loop (docs/drivers/gpu-userspace.md, patch 0007). `sysmem,fbflushall` puts that flush before every draw of those
# passes and `sysmem,nofbflush` takes it out altogether, so the question "is a glass draw missing the flush?" becomes a pair
# of panel shots instead of an interpretation.
#
# The knob is a file, not a boot argument (/private/var/ngpu/debug/tu-debug, read when a process opens the GPU), so the arm
# needs no reflash - but WindowServer reads it once, so the arm only reaches the panel after a restart. That restart is the
# same restart the acceptance chain grades, which is why the leg waits for the boot and settles before it shoots.
#   tooling/native/tu-debug-ab.ps1 -Tag tuab1 -Arm 'sysmem,fbflushall' [-Baseline out\shots\glass-1206-1415.png]
#   tooling/native/tu-debug-ab.ps1 -Tag tuab2 -Restore                  # put the value the first leg found back
param([string]$Board = '192.168.31.98', [int]$SshPort = 2222, [string]$Tag = 'tuab',
       [string]$Arm = 'sysmem,fbflushall', [string]$Rect = '60,160,180,240', [string]$Baseline = '',
       [int]$SettleS = 240, [int]$RestartLimit = 900, [switch]$Restore, [string]$OutDir = 'out\shots', [string]$StateTag = '')
$ErrorActionPreference = 'Continue'
Set-Location (Join-Path $PSScriptRoot '..\..')
$KEY = 'retained\backups\usb-dev-key\dev2'
$UKH = Join-Path $env:TEMP 'piano-known-hosts'
$FILE = '/private/var/ngpu/debug/tu-debug'
$log = "logs\$Tag-tu-ab.log"
function L([string]$m) { $line = (Get-Date -Format 'HH:mm:ss') + ' | ' + $m; Add-Content -Path $log -Value $line; $line }
function SH([string]$c) { (ssh -i $KEY -p $SshPort -o StrictHostKeyChecking=no -o UserKnownHostsFile=$UKH -o ConnectTimeout=8 "root@$Board" $c 2>&1) }
# The shared ask from board-up.ps1: an unanchored search for the word 'up' also matches the echoed source of a failing
# command, which is the drift tests/test-board-up.ps1 exists to catch.
. (Join-Path $PSScriptRoot 'board-up.ps1')
function Alive { return (Test-UpRead (((SH $script:UpMarkerAsk) | Out-String))) }
# The value to put back belongs to the leg that first read it, not to this leg's own tag, so the pair names the state file
# explicitly: panel-content writes logs/<Prefix>tufb-tudebug.value, panel-content-back reads it under -StateTag.
$state = "logs\$(if ($StateTag) { $StateTag } else { $Tag })-tudebug.value"
if (-not (Alive)) { L 'FAIL: no macOS shell before the arm'; exit 1 }
. (Join-Path $PSScriptRoot 'board-follow.ps1')
$live = Resolve-LiveBoard $Board $SshPort
if ($live -ne $Board) { L ('board: now at ' + $live + ' (the leg was handed ' + $Board + ')') }
$Board = $live
$before = ((SH ("cat " + $FILE + " 2>/dev/null | tr -d '\r\n'")) -join '').Trim()
if ($Restore) {
  if (-not (Test-Path $state)) { L "FAIL: no saved value to restore ($state; the arm leg saves it under its own tag, pass -StateTag)"; exit 1 }
  $want = (Get-Content $state -Raw).Trim()
} else {
  Set-Content -NoNewline -Path $state -Value $before
  $want = $Arm
}
if ($want -eq '') { $write = "rm -f $FILE" } else { $write = "mkdir -p /private/var/ngpu/debug; printf '%s\n' '" + $want + "' > " + $FILE }
L ('arm asked for: ' + $(if ($want -eq '') { '(no file)' } else { $want }) + '; the boot had: ' + $(if ($before -eq '') { '(no file)' } else { $before }))
L ('write: ' + ((SH $write) -join ' '))
L ('file now reads: ' + ((SH ("cat " + $FILE + " 2>/dev/null | tr -d '\r\n'")) -join '').Trim())
$upBefore = ((SH 'uptime') -join ' ')
L ('restarting; uptime before: ' + $upBefore.Trim())
SH '/sbin/shutdown -r now' | Out-Null
$deadline = (Get-Date).AddSeconds($RestartLimit)
$back = $false
while ((Get-Date) -lt $deadline) {
  Start-Sleep 20
  # The restart this leg asks for moves the tablet to a new link-local address, so the wait has to follow it the way
  # overnight-suite does: the recorded address dies with the boot that made it, and a leg that keeps ringing it reports
  # FAIL: no shell inside 900 s on a board that came back in two minutes.
  $live = Resolve-LiveBoard $Board $SshPort
  if ($live -ne $Board) { L ('board: now at ' + $live + ' after the restart (was ' + $Board + ')'); $Board = $live }
  if (-not (Alive)) { continue }
  $nowUptime = ((SH 'uptime') -join ' ')
  $back = $true
  L ('the board answers again: ' + $nowUptime.Trim())
  break
}
if (-not $back) { L ('FAIL: no shell inside ' + $RestartLimit + ' s of the restart'); exit 4 }
L ('settling ' + $SettleS + ' s for the desktop and the widgets')
Start-Sleep $SettleS
$shot = Join-Path $OutDir ($Tag + '-panel.png')
$remote = '/tmp/' + $Tag + '.png'
L ('shot: ' + ((SH ("/usr/local/bin/gop-shot " + $remote)) -join ' '))
& scp -i $KEY -P $SshPort -o StrictHostKeyChecking=no -o UserKnownHostsFile=$UKH ("root@" + $Board + ":" + $remote) $shot 2>&1 | Out-Null
if (-not (Test-Path $shot)) { L 'FAIL: no panel shot'; exit 5 }
L ('shot on the host: ' + $shot)
$says = (Get-ChildItem 'logs\usb-console\resident\*.log' | Sort-Object LastWriteTime -Descending | Select-Object -First 1)
$tu = if ($says) { (Select-String -Path $says.FullName -Pattern 'TU_DEBUG=' | Select-Object -Last 1) } else { $null }
L ('WindowServer says: ' + $(if ($tu) { $tu.Line.Trim() } else { 'no TU_DEBUG= line in ' + $(if ($says) { $says.Name } else { 'any resident log' } + '; the arm is unproven on the process') }))
$first = if ($Baseline) { $Baseline } else { (Get-ChildItem (Join-Path $OutDir 'glass-*.png') | Sort-Object LastWriteTime | Select-Object -First 1).FullName }
if (-not (Test-Path $first)) { L 'verdict: report only, no baseline shot to pair with'; exit 0 }
$out = (& python tooling\native\widget-ink.py $first $shot --rect $Rect 2>&1) -join "`n"
Add-Content -Path $log -Value $out
$out -split "`n" | ForEach-Object { if ($_) { L $_ } }
