# Does Safari survive its own start on this set, and when it dies, is it Apple's GL-on-Metal device init?
#
# The crash report of 2026-12-08 16:55 aborted in GLDDeviceRec::initWithDisplayMask through MTLReleaseAssertionFailure
# ("Unknown GPU!!", line 405): Apple's CGL renderer refuses a Metal device that answers NO to MTLGPUFamilyApple7/Apple5, and
# the bundle on the medium predates frontend 0015, the patch that answers for that caller
# (docs/results-2026-12-08-the-metal-bundle-on-the-medium-stops-at-frontend-0014-so-every-cgl-client-hits-apples-unknown-gpu-assert.md).
# The question that decides how big that is has never been answered on the bench: does every Safari start after the GPU is up
# die, or only some? This round answers it with no hand on the tablet - it reads the CGL publication out of the registry,
# starts Safari as the console user N times on a local page, and reports which crash reports appeared and what they say.
#
#   tooling/native/safari-launch-probe.ps1 [-Board <addr>] [-Tag ul182saf1] [-Launches 3] [-WaitSeconds 25] [-LeaveUp]
param([string]$Board = '192.168.31.98', [int]$SshPort = 2222, [string]$Key = 'retained\backups\usb-dev-key\dev2',
      [string]$Tag = 'saflaunch', [int]$Launches = 3, [int]$WaitSeconds = 25, [switch]$LeaveUp,
      [string]$Url = '', [string]$Log = '')
$ErrorActionPreference = 'Continue'
Set-Location (Join-Path $PSScriptRoot '..\..')
$UKH = '-oUserKnownHostsFile=' + $env:TEMP + '\piano-known-hosts'
$SSH = @('-n', '-p', "$SshPort", '-i', $Key, '-o', 'StrictHostKeyChecking=no', $UKH, '-o', 'BatchMode=yes', '-o', 'LogLevel=ERROR',
         '-o', 'ConnectTimeout=10', '-o', 'ServerAliveInterval=5', '-o', 'ServerAliveCountMax=3')
if (-not $Log) { $Log = 'logs\' + $Tag + '-safari-launch.log' }
$leaf = 'safari-launch-probe.html'
if (-not $Url) { $Url = 'file:///tmp/' + $leaf }
function L([string]$m) { $line = (Get-Date -Format 'HH:mm:ss') + ' | ' + $m; Add-Content -Path $Log -Value $line; $line }
function Board([string]$c) { ((& ssh @SSH ('root@' + $Board) $c 2>&1) | ForEach-Object { "$_" }) }
# Crash reports live in two places: the system one and the console user's own (the Safari report of 16:55 was the latter).
$DIRS = '/Library/Logs/DiagnosticReports /Users/piano/Library/Logs/DiagnosticReports'
function Reports { @((Board ('for d in ' + $DIRS + '; do ls -t $d 2>/dev/null | grep -E "^(Safari|WebContent)" | sed "s|^|$d/|"; done'))) }
. (Join-Path $PSScriptRoot 'board-follow.ps1')
$live = Resolve-LiveBoard $Board $SshPort
if ($live -ne $Board) { L ('board: now at ' + $live + ' (the leg was handed ' + $Board + ')') }
$Board = $live
if ((Board 'echo SL_UP') -notmatch 'SL_UP') { L 'FAIL: the board does not answer ssh'; exit 2 }
L ('=== safari launch probe ' + $Tag + ' on ' + $Board + ': ' + $Launches + ' starts of ' + $Url + ', ' + $WaitSeconds + ' s each ===')
L ('boot: ' + ((Board 'sysctl -n kern.boottime') -join ' '))
# The CGL publication is what puts Apple's renderer in the process at all: with no IOGLBundleName libGFXShared enumerates
# zero renderers and gldCreateDevice is never called, so the line below is the arm this probe is reading.
L ('registry: ' + ((Board 'ioreg -l -c AGXAccelerator 2>/dev/null | grep -E "IOGLBundleName|IOGLESBundleName|MetalPluginName" | head -3') -replace '\s+', ' '))
Board ('printf "<html><body style=margin:0;background:#123456></body></html>" > /tmp/' + $leaf) | Out-Null
$crashed = 0
for ($i = 1; $i -le $Launches; $i++) {
  $before = @(Reports)
  if ($i -gt 1) { Board 'pkill -x Safari 2>/dev/null; sleep 5; echo quit' | Out-Null }
  L ('launch ' + $i + ': ' + ((Board ("launchctl asuser 501 open -a Safari '" + $Url + "'")) -join ' '))
  Start-Sleep -Seconds $WaitSeconds
  $alive = (Board 'pgrep -x Safari 2>/dev/null | head -1')
  $after = @(Reports)
  $new = @($after | Where-Object { $before -notcontains $_ })
  $sig = ''
  if ($new) {
    $crashed++
    $sig = ((Board ("grep -m8 -ohE 'MTLReleaseAssertionFailure|GLDDeviceRec::initWithDisplayMask|Unknown GPU|abort\(\) called|SIGABRT|SIGBUS' '" + ($new | Select-Object -First 1) + "' 2>/dev/null | sort -u")) -join ' ')
  }
  L ('launch ' + $i + ': safari=' + $(if ($alive) { 'up pid ' + $alive } else { 'not running' }) + ' new-reports=' + $new.Count +
     $(if ($new) { ' [' + ((($new | ForEach-Object { Split-Path $_ -Leaf }) -join ', ')) + '] signature: ' + $sig }))
}
if (-not $LeaveUp) { Board 'pkill -x Safari 2>/dev/null; echo cleared' | Out-Null }
$total = @(Reports).Count
$verdict = if ($crashed -eq 0) { 'VERDICT: PASS - ' + $Launches + ' starts, no Safari or WebContent report appeared (' + $total + ' in total on the unit)'; }
           else { 'VERDICT: FAIL - ' + $crashed + ' of ' + $Launches + ' starts left a crash report (' + $total + ' in total on the unit)' }
L $verdict
L ('log -> ' + $Log)
Write-Output ('safari launch probe ' + $Tag + ': ' + $verdict + ' - log ' + $Log)
if ($crashed) { exit 4 } else { exit 0 }
