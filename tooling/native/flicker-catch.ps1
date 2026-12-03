# Catch the pointer-drag flicker with nobody at the glass: inject-driven motion plus the panel's own scanout stills.
#
# docs/display-flip-release-period.md leaves two steps to be run on the tablet, and both were blocked on the same thing: the
# pointer has to move for real. A CGEvent drag posted over ssh never reaches WindowServer (before/after stills diff to 0), so
# panel-drag-shots.ps1 -NoDrag could only photograph whatever a finger did, and the owner is not at the tablet during the day.
# piano-touch-inject=1 (a diagnostic boot argument, never in a daily line) lets root play scripted contacts through
# machdep.piano_touch_inject, and they go through the tracker, the gestures and the HID path exactly as a finger's would
# (tooling/native/touch-inject-slide.ps1), so the motion here is real input rather than a synthetic event.
#
# What it does per stage: start a board-side loop of back-and-forth slides, run panel-drag-shots.ps1 -NoDrag over that motion
# (its -Stage sets machdep.native_gop_flip_lossless, which is the differential the design note asks for), and stop the motion.
# Reading the result: a still desktop that diffs to zero in both stages and a drag stage whose differences stay inside the swept
# rows is clean; whole-panel differences, or bands outside the swept rows, in the flip stage that vanish in the copy stage put the
# artifact on the direct-flip path, which is the claim the note wants caught red-handed before any change to flip completion.
# The flip path's own counters (swaps submitted / shown / dropped, times a newer swap queued behind the waiting one) are on the
# console; console-witness.ps1 owns that port, so this tool does not open it.
#   tooling/native/flicker-catch.ps1 -Tag ul98flip                     # both stages
#   tooling/native/flicker-catch.ps1 -Tag ul98flip -Stages flip -Shots 30
param([string]$Board = '192.168.31.98', [int]$SshPort = 2222, [string]$Tag = 'flick',
      [string]$Key = 'retained\backups\usb-dev-key\dev2', [ValidateSet('flip,copy','copy','flip')][string]$Stages = 'flip,copy',
      [int]$Reps = 14, [int]$SlideMs = 1800, [int]$Shots = 18)
$ErrorActionPreference = 'Continue'
Set-Location (Join-Path $PSScriptRoot '..\..')
$UKH = '-oUserKnownHostsFile=' + (Join-Path $env:TEMP 'piano-known-hosts')
$Q = [string][char]39
function Board([string]$c) { ((& ssh -n -p $SshPort -i $Key -o StrictHostKeyChecking=no $UKH -o BatchMode=yes -o LogLevel=ERROR -o ConnectTimeout=10 -o ServerAliveInterval=5 -o ServerAliveCountMax=3 ('root@' + $Board) $c 2>&1) -join ' ') }
$LOG = 'logs\' + $Tag + '-flicker-catch.log'
function L([string]$m) { $line = (Get-Date -Format 'HH:mm:ss') + ' | ' + $m; Add-Content -Path $LOG -Encoding ascii -Value $line; $line }
$inj = [regex]::Match((Board 'ioreg -l -w 0 | grep -o -e "piano-touch-inject=[0-9a-z]*"'), 'piano-touch-inject=([0-9a-z]+)')
if (-not $inj.Success -or $inj.Groups[1].Value -eq '0') { L 'REFUSE: this boot has no piano-touch-inject=1, so root cannot play a script; a diagnostic round carries it and the daily line does not'; exit 3 }
if ((Board 'test -x /Users/Shared/piano-pointer && echo yes') -notmatch 'yes') { L 'REFUSE: /Users/Shared/piano-pointer is not on the board (tooling/native/piano-pointer.c, staged by daily-checks)'; exit 3 }
# Panel pixels are 3200 x 2136 (TouchMatrix.h); one slide covers 90 % of the long way at the mid line, then comes back.
$sLR = ([string]([int]($SlideMs / 20))) + ':160,1068 ' + $SlideMs + ':3040,1068 100:'
$sRL = ([string]([int]($SlideMs / 20))) + ':3040,1068 ' + $SlideMs + ':160,1068 100:'
function Motion([string]$op) {
  # The loop's own pid goes in a file, so stopping it is a kill by pid rather than a pattern that would also match the killer.
  if ($op -eq 'stop') { return (Board 'kill $(cat /Users/Shared/flicker-motion.pid 2>/dev/null) 2>/dev/null; pkill -x sysctl 2>/dev/null; echo motion stopped') }
  $inner = 'for i in $(seq 1 ' + $Reps + '); do sysctl -w machdep.piano_touch_inject=' + $Q + $sLR + $Q + '; sysctl -w machdep.piano_touch_inject=' + $Q + $sRL + $Q + '; done; echo motion done'
  return (Board ('nohup sh -c ' + $Q + $inner + $Q + ' > /Users/Shared/flicker-motion.log 2>&1 & echo $! > /Users/Shared/flicker-motion.pid; echo motion started'))
}
L ('=== flicker-catch ' + $Tag + ' stages ' + $Stages + ' (inject ' + $inj.Groups[1].Value + ', ' + $Reps + ' round trips of ' + $SlideMs + ' ms)')
foreach ($stage in ($Stages -split ',')) {
  $before = (Board '/Users/Shared/piano-pointer once')
  L ($stage + ': cursor before ' + ($before -replace '\s+', ' '))
  L ($stage + ': ' + (Motion 'start'))
  $out = (& powershell -NoProfile -ExecutionPolicy Bypass -File tooling\native\panel-drag-shots.ps1 -Board $Board -SshPort $SshPort -Tag ($Tag + $stage) -Stage $stage -NoDrag -Shots $Shots 2>&1)
  Add-Content -Path $LOG -Encoding ascii -Value ($out | ForEach-Object { '    ' + (($_ -replace '\s+', ' ')) })
  L ($stage + ': panel-drag-shots exit=' + $LASTEXITCODE + ', ' + @($out | Where-Object { $_ -match 'stage ->|now:|hold:' }).Count + ' instrument lines (quoted in the log)')
  L ($stage + ': ' + (Motion 'stop'))
  $after = (Board '/Users/Shared/piano-pointer once')
  # A difference only means something as a share of the panel and a place on it: the swept rows are expected, a band outside them is the artifact.
  function Fracs([string]$kind) { @($out | Where-Object { $_ -match ('^' + $kind + ' d') } | Select-String -Pattern 'diff=(\d+) of (\d+)' | ForEach-Object { [pscustomobject]@{ f = [double]$_.Matches[0].Groups[1].Value / [double]$_.Matches[0].Groups[2].Value; line = $_.ToString() } }) }
  $idle = Fracs 'idle'; $drag = Fracs 'drag'
  $nIdle = @($out | Where-Object { $_ -match '^idle d' }).Count; $nDrag = @($out | Where-Object { $_ -match '^drag d' }).Count
  L ($stage + ': cursor after ' + ($after -replace '\s+', ' '))
  L ($stage + ': idle pairs ' + $idle.Count + '/' + $nIdle + ' differ, worst ' + $(if ($idle.Count) { ('{0:P4}' -f ($idle | ForEach-Object f | Measure-Object -Maximum).Maximum) } else { 'none' }) + '; drag pairs ' + $drag.Count + '/' + $nDrag + ' differ, worst ' + $(if ($drag.Count) { ('{0:P4}' -f ($drag | ForEach-Object f | Measure-Object -Maximum).Maximum) } else { 'none' }))
  if ($drag) { L ($stage + ': widest drag difference: ' + (($drag | Sort-Object f -Descending | Select-Object -First 1).line -replace '\s+', ' ')) }
}
L 'read the log: differences confined to the swept rows are the pointer; whole-panel differences or bands outside them, in flip and gone in copy, are the direct flip'
L ('motion log: ' + (Board 'tail -2 /Users/Shared/flicker-motion.log'))
L ('done; stills in logs\shots-<tag><stage>, quotations in ' + $LOG)