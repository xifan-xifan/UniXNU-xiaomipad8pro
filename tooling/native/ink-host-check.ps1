# Our own drawing on the glass, from an app LaunchServices starts, graded on the panel.
#
# Why this exists: a binary started over ssh never reaches the screen, and for a while that read as
# "self-drawn apps cannot be displayed", which closed off every question about the layer tree that
# does not want to go through a browser. The door is `launchctl asuser 501 open <bundle>.app` - an app
# bundle, opened, rather than a binary exec'd. InkHost (tooling/native/ink-host/main.m) then draws a
# black plate with two corner marks and sixteen cells: eight CoreGraphics primitives painted into the
# window's own backing store, and the same alpha questions as CoreAnimation layers, which is the shape
# WebKit hands the render server.
#
#   tooling/native/ink-host-check.ps1                       # push, open, shoot, grade, close
#   tooling/native/ink-host-check.ps1 -Tag inkhost2 -InkFloor 60
#
# The app is a fullscreen plate at the screen-saver level, so this leg always closes it - on a FAIL
# too, because leaving it up costs the owner their desktop.
param([string]$Board = '192.168.31.98', [int]$SshPort = 2222, [string]$Key = 'retained\backups\usb-dev-key\dev2',
      [string]$Tag = 'inkhost', [string]$Tarball = 'out\native-tools\inkhost.tgz',
      [string]$Spec = 'cg plain,cg fill .6,cg setalpha .6,cg layer .6,cg layer rect,cg clip mask,cg screen,cg image .6,ca group .6,ca nested .8x.8,ca mask layer,ca screen .6,ca plain,ca layer .6,ca shape,ca blur0',
      [int]$Cols = 8, [int]$Rows = 2, [int]$InkFloor = 800, [int]$WaitSeconds = 5,
      [string]$OutDir = 'out\shots', [string]$Log = '')
$ErrorActionPreference = 'Continue'
Set-Location (Join-Path $PSScriptRoot '..\..')
$UKH = '-oUserKnownHostsFile=' + $env:TEMP + '\piano-known-hosts'
$KH = $env:TEMP + '\piano-known-hosts'
$SSH = @('-n','-p',"$SshPort",'-i',$Key,'-o','StrictHostKeyChecking=no',$UKH,'-o','BatchMode=yes','-o','LogLevel=ERROR','-o','ConnectTimeout=10','-o','ServerAliveInterval=5','-o','ServerAliveCountMax=3')
if (-not $Log) { $Log = 'logs\' + $Tag + '-ink-host.log' }
function L([string]$m) { $line = (Get-Date -Format 'HH:mm:ss') + ' | ' + $m; Add-Content -Path $Log -Value $line; $line }
function SH([string]$c) { ((& ssh @SSH ('root@' + $Board) $c 2>&1) | ForEach-Object { "$_" }) }
if ((SH 'echo IH_UP') -notmatch 'IH_UP') { L 'FAIL: the board does not answer ssh'; exit 2 }
if (-not (Test-Path $Tarball)) { L ("FAIL: no app tarball at " + $Tarball + ' - build it on the Mac with tooling/native/ink-host/build-on-mac.sh'); exit 2 }
if (-not (Test-Path $OutDir)) { New-Item -ItemType Directory -Path $OutDir | Out-Null }
$stamp = Get-Date -Format 'MMdd-HHmmss'

& scp -i $Key -P $SshPort -o StrictHostKeyChecking=no $UKH -o BatchMode=yes -o LogLevel=ERROR $Tarball ('root@' + $Board + ':/Users/Shared/') 2>&1 | Out-Null
L ('push: ' + ((SH 'ls -l /Users/Shared/inkhost.tgz 2>&1 | awk ''{print $5, $9}''') -join ' '))
L ('unpack: ' + ((SH 'pkill -x InkHost; sleep 1; cd /Users/Shared && rm -rf InkHost.app && tar xzf inkhost.tgz && chmod +x InkHost.app/Contents/MacOS/InkHost && echo unpacked') -join ' '))
$openCmd = 'launchctl asuser 501 open /Users/Shared/InkHost.app; sleep {0}; echo "pid=$(pgrep -x InkHost | head -1)"' -f $WaitSeconds
L ('open: ' + ((SH $openCmd) -join ' '))
if ((SH 'pgrep -x InkHost') -notmatch '\d') {
  L 'FAIL: InkHost is not running, so nothing of ours was on the panel'
  exit 3
}
$shot = Join-Path $OutDir ($Tag + '-' + $stamp + '.png')
$remote = '/tmp/' + $Tag + '-' + $stamp + '.png'
L ('shot: ' + ((SH ('rm -f ' + $remote + '; for i in 1 2 3 4; do /usr/local/bin/gop-shot ' + $remote + ' >/dev/null 2>&1 && break; sleep 2; done; ls -l ' + $remote + ' 2>&1 | awk ''{print $5}''')) -join ' '))
& scp -i $Key -P $SshPort -o StrictHostKeyChecking=no $UKH -o BatchMode=yes -o LogLevel=ERROR ('root@' + $Board + ':' + $remote) $shot 2>&1 | Out-Null
SH ('rm -f ' + $remote) | Out-Null
$closed = (SH 'pkill -x InkHost; sleep 1; pgrep -x InkHost | head -1') -join ' '
L ('closed: ' + ($(if ($closed) { 'still running: ' + $closed } else { 'yes' })))
if (-not (Test-Path $shot)) { L 'FAIL: no panel shot'; exit 5 }
$grade = (& python tooling\native\ink-ladder.py $shot --spec $Spec --cols $Cols --rows $Rows --ink-floor $InkFloor 2>&1) | ForEach-Object { "$_" }
$grade | Where-Object { $_ -notmatch 'DeprecationWarning|getdata' } | ForEach-Object { L $_ }
Copy-Item $shot ($shot -replace '\.png$', '-graded.png') -ErrorAction SilentlyContinue
if ($grade -match '^verdict: all') { exit 0 } elseif ($grade -match '^verdict: unreadable') { exit 4 } else { exit 1 }
