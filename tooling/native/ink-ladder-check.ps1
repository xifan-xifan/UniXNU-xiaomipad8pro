# Which drawing primitives actually reach the panel? Ink ladder as one round with no hand on the tablet.
#
# The owner's report of 2026-12-06: bilibili's white controls stay invisible until the pointer is on them, and the desktop
# calendar plate shows no content. Those are two questions, and only one of them is about pixels: the calendar plate is
# ChronoCore placeholder art because no widget content host ever ran (widget-host-check.ps1), while the page controls are
# a paint path. This tool answers the paint-path question by drawing 15 white probes, one per primitive, in a page that
# fills the web viewport, and grading the panel shot against the grid the page itself pins with two corner markers.
#
#   tooling/native/ink-ladder-check.ps1 [-Tag ladder01] [-WaitSeconds 10]
#   the icon family (bilibili control mechanisms): -Page tooling\native\assets\icon-ladder.html
#     -Spec "control,div svg36,span svg36,span circle,span css-size,div css-size,span png,span text,span inline,svg inline,span relative,bili full" -Cols 4 -Rows 3 -InkFloor 300
param([string]$Board = '192.168.31.98', [int]$SshPort = 2222, [string]$Key = 'retained\backups\usb-dev-key\dev2',
      [string]$Tag = 'ladder', [int]$WaitSeconds = 10, [string]$OutDir = 'out\shots', [string]$Log = '',
      [string]$Page = '', [string]$Spec = '', [int]$Cols = 4, [int]$Rows = 3, [int]$InkFloor = 0, [int]$ShotTries = 6)
$ErrorActionPreference = 'Continue'
Set-Location (Join-Path $PSScriptRoot '..\..')
$UKH = '-oUserKnownHostsFile=' + $env:TEMP + '\piano-known-hosts'
$KH = $env:TEMP + '\piano-known-hosts'
$SSH = @('-n','-p',"$SshPort",'-i',$Key,'-o','StrictHostKeyChecking=no',$UKH,'-o','BatchMode=yes','-o','LogLevel=ERROR','-o','ConnectTimeout=10','-o','ServerAliveInterval=5','-o','ServerAliveCountMax=2')
if (-not $Log) { $Log = 'logs\' + $Tag + '-ink-ladder.log' }
function L([string]$m) { $line = (Get-Date -Format 'HH:mm:ss') + ' | ' + $m; Add-Content -Path $Log -Value $line; $line }
function SH([string]$c) { ((& ssh @SSH ('root@' + $Board) $c 2>&1) | ForEach-Object { "$_" }) }
. (Join-Path $PSScriptRoot 'board-follow.ps1')
. (Join-Path $PSScriptRoot 'harness-crash.ps1')   # the page here is Safari's; a Safari that aborted says so (harness-crash.ps1)
$live = Resolve-LiveBoard $Board $SshPort
if ($live -ne $Board) { L ('board: now at ' + $live + ' (the leg was handed ' + $Board + ')') }
$Board = $live
if ((SH 'echo LAD_UP') -notmatch 'LAD_UP') { L 'FAIL: the board does not answer ssh'; exit 2 }
. (Join-Path $PSScriptRoot 'session-gate.ps1')
$gateRun = if (Get-Command Board -ErrorAction SilentlyContinue) { { param($c) Board $c } } else { { param($c) SH $c } }
if (-not (Test-AquaSession $gateRun { param($m) L $m })) { L 'session: nothing to grade, so the round stops here (exit 6)'; exit 6 }
if (-not (Test-Path $OutDir)) { New-Item -ItemType Directory -Path $OutDir | Out-Null }
$stamp = Get-Date -Format 'MMdd-HHmmss'
$leaf = "ink-ladder-$stamp.html"
$remotePage = '/Users/Shared/' + $leaf
$asset = if ($Page) { $Page } else { 'tooling\native\assets\ink-ladder.html' }
& scp -i $Key -P $SshPort -o StrictHostKeyChecking=no -oUserKnownHostsFile=$KH -o BatchMode=yes -o LogLevel=ERROR $asset ('root@' + $Board + ':' + $remotePage) 2>&1 | Out-Null
L ('page: ' + ((SH ('ls -l ' + $remotePage)) -join ' '))
$opened = Get-Date
L ('open: ' + ((SH ("launchctl asuser 501 open -a Safari 'file:///Users/Shared/$leaf#live'")) -join ' '))
Start-Sleep -Seconds $WaitSeconds
$shot = Join-Path $OutDir ($Tag + '-' + $stamp + '.png')
$remote = '/tmp/' + $Tag + '-' + $stamp + '.png'
# The page has to be painting at the moment of the shot. A quiet page gives the panel back to the boot framebuffer between
# latches, gop-shot answers source=boot, and the grade reads black whatever the primitives can do (2026-12-11: six legs of
# the mask-image regrade were lost that way, and the exit code made it look like an unreadable grid). The page's #live bar
# keeps frames latching, and a boot-sourced shot now stops the leg with its own verdict instead of borrowing the grader's.
$sourced = ''
for ($try = 1; $try -le $ShotTries; $try++) {
  $out = ((SH ('caffeinate -u -t 3 >/dev/null 2>&1; /usr/local/bin/gop-shot ' + $remote + ' 2>&1 | head -1')) -join ' ')
  $idle = ((SH ('sysctl -n machdep.piano_dpu_idle_state 2>&1 | tr -s "\n" " "')) -join '').Trim()
  L ('shot try ' + $try + ': ' + $out + ' idle=' + $idle)
  if ($out -match 'source=flip') { $sourced = 'flip'; break }
  Start-Sleep -Seconds 2
}
if ($sourced -ne 'flip') { L ('FAIL: the panel was never on the page - no live flip target in ' + $ShotTries + ' tries, so the primitives are ungraded rather than failed'); exit 4 }
& scp -i $Key -P $SshPort -o StrictHostKeyChecking=no -oUserKnownHostsFile=$KH -o BatchMode=yes -o LogLevel=ERROR ('root@' + $Board + ':' + $remote) $shot 2>&1 | Out-Null
SH ("rm -f $remote $remotePage") | Out-Null
if (-not (Test-Path $shot)) { L 'FAIL: no panel shot'; exit 5 }
$pyArgs = @('tooling\native\ink-ladder.py', $shot)
if ($Spec) { $pyArgs += @('--spec', $Spec, '--cols', "$Cols", '--rows', "$Rows") }
if ($InkFloor -gt 0) { $pyArgs += @('--ink-floor', "$InkFloor") }
$grade = (& python @pyArgs 2>&1) | ForEach-Object { "$_" }
$grade | ForEach-Object { L $_ }
# An unreadable grid has two shapes the panel cannot separate: a page whose marks the solver cannot lay out, and no page at
# all because Safari aborted on the CGL gate a second after the open. The unit's own report is the tie-breaker.
if ($grade -match '^verdict: unreadable') { L ('page host: ' + (HarnessCrashLine { param($c) SH $c } 'Safari' $opened)) }
Copy-Item $shot ($shot -replace '\.png$', '-graded.png') -ErrorAction SilentlyContinue
if ($grade -match '^verdict: all') { exit 0 } elseif ($grade -match '^verdict: unreadable') { exit 3 } else { exit 1 }

