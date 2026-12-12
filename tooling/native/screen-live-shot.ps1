# Live frames of the desktop as WindowServer composes it, while something is actually moving.
#
# gop-shot reads the panel's scan-out memory and refuses a frame whose pixels span two presentations (EBUSY with
# reason=final-epoch), so it photographs an idle desktop and nothing playing. Why not ssh screencapture: run from a ssh or
# bsexec context it prints "could not create image from display", because the capture needs the console user's GUI session;
# run it inside a gui/501 launchd agent and it works. TCC's screen-recording grant is on /usr/sbin/screencapture as the
# responsible process, so the agent's Program[0] has to be that binary itself: wrapping it in /bin/sh makes /bin/sh the
# responsible process and the capture comes back denied with that same message.
#
# Two things made earlier versions of this tool report "0 frames" while a hand-made agent on the same board worked, and both
# are silent: a plist written by defaults(1) carries com.apple.quarantine from cfprefsd, which launchd refuses with
# "Bootstrap failed: 5: Input/output error" until xattr -c takes it off; and a NEW label per frame registers a NEW login
# item, so every frame posted another "App 后台活动: screencapture 可在后台运行" banner onto the panel - which is the thing
# this tool is supposed to be photographing. So the agent is built once, under one label, and only its output path moves.
#
#   tooling/native/screen-live-shot.ps1 -Board 169.254.26.249 -Tag live1 [-Frames 6] [-EveryMs 500] [-OutDir .shots\live]
param([string]$Board = '', [int]$SshPort = 2222, [string]$Tag = 'live', [int]$Frames = 4, [int]$EveryMs = 500,
      [string]$OutDir = '.shots\live', [string]$Uid = '501', [switch]$Debug, [switch]$LeaveAgent)
$ErrorActionPreference = 'Continue'
Set-Location (Join-Path $PSScriptRoot '..\..')
$KEY = 'retained\backups\usb-dev-key\dev2'
$KH = Join-Path $env:TEMP 'piano-known-hosts'
function Board1([string]$c) { (((& ssh -n -p $SshPort -i $KEY -o BatchMode=yes -o StrictHostKeyChecking=no -o UserKnownHostsFile=$KH -o LogLevel=ERROR -o ConnectTimeout=15 "root@$Board" $c 2>&1) | ForEach-Object { "$_" }) -join ' ') -replace "`r", '' }
if (-not $Board) { $Board = (((& powershell -NoProfile -ExecutionPolicy Bypass -File tooling\native\board-address.ps1) -join '') -split ' ')[0] }
if (-not $Board) { 'no board: pass -Board or bring the link up'; exit 3 }
New-Item -ItemType Directory -Force -Path $OutDir | Out-Null
$label = 'com.unixnu.sclive'
$agent = '/Users/piano/Library/LaunchAgents/' + $label + '.plist'
$seed = 'rm -f ' + $agent + ';' +
        ' defaults write ' + $agent + ' Label -string ' + $label + ';' +
        ' defaults write ' + $agent + ' ProgramArguments -array-add /usr/sbin/screencapture -x /tmp/sclive.png;' +
        ' defaults write ' + $agent + ' StandardErrorPath -string /tmp/sclive.err;' +
        ' defaults write ' + $agent + ' RunAtLoad -bool yes;' +
        ' chown ' + $Uid + ':staff ' + $agent + '; chmod 644 ' + $agent + '; xattr -c ' + $agent + ';' +
        ' plutil -lint ' + $agent + ' 2>&1 | tail -1'
'board: ' + $Board + '  agent: ' + (Board1 $seed)
$rows = @()
for ($i = 1; $i -le $Frames; $i++) {
  $remote = '/tmp/' + $Tag + '-' + $i + '.png'
  $boot = Board1 ('plutil -replace ProgramArguments.2 -string ' + $remote + ' ' + $agent +
                  '; plutil -replace StandardErrorPath -string ' + $remote + '.err ' + $agent +
                  '; rm -f ' + $remote + ' ' + $remote + '.err;' +
                  ' launchctl asuser ' + $Uid + ' launchctl bootout gui/' + $Uid + '/' + $label + ' >/dev/null 2>&1;' +
                  ' launchctl asuser ' + $Uid + ' launchctl bootstrap gui/' + $Uid + ' ' + $agent + ' 2>&1')
  $ls = Board1 ('for i in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20; do [ -s ' + $remote + ' ] && break; sleep 0.4; done; ls -l ' + $remote + ' 2>&1 | tail -1; echo ERR=' + '; head -c 160 ' + $remote + '.err 2>&1')
  Start-Sleep -Milliseconds $EveryMs
  $local = Join-Path $OutDir ($Tag + '-' + $i + '.png')
  [void](& scp -P $SshPort -i $KEY -o BatchMode=yes -o StrictHostKeyChecking=no -o UserKnownHostsFile=$KH -q ('root@' + $Board + ':' + $remote) $local 2>&1)
  $sz = if (Test-Path $local) { (Get-Item $local).Length } else { 0 }
  $rows += ('frame ' + $i + ': ' + $ls + ' | local ' + $sz + ' B')
  if ($Debug) { $rows += ('   start: ' + $boot) }
}
if (-not $LeaveAgent) { Board1 ('launchctl asuser ' + $Uid + ' launchctl bootout gui/' + $Uid + '/' + $label + ' >/dev/null 2>&1; rm -f ' + $agent + '; true') | Out-Null }
$rows | ForEach-Object { $_ }
$got = @($rows | Where-Object { $_ -match '^frame ' -and $_ -notmatch 'local 0 B' }).Count
'live shots: ' + $got + ' of ' + $Frames + ' in ' + $OutDir + '\' + $Tag
if ($got -lt $Frames) { 'note: no file means the agent never ran; -Debug prints what launchd said on the start: line'; exit 1 }
exit 0
