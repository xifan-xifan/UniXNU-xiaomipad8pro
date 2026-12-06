# Does a desktop widget have a content host, and does its content reach the panel? Ask in one line, with no hand on the tablet.
#
# Why this exists as its own tool: two owner reports that looked like one glass bug are two different things. The Dock, the menu bar and
# Finder's labels reach the panel, while the calendar widget shows ChronoCore's own placeholder (a dashed grid and a minus circle), which
# is what the desktop shows when no WidgetRenderer is alive to rasterize a timeline (docs/results-2026-11-29-the-looping-picture-was-the-
# desktop-widgets-cross-fading-forever.md saw pgrep -x WidgetRenderer at 0 and never closed it). The ink number next to the process count
# keeps the two explanations apart: a host that is alive but paints nothing is a panel problem, a host that is absent is not.
#
#   tooling/native/widget-host-check.ps1                      # count the hosts, shoot the desktop, grade the calendar plate
#   tooling/native/widget-host-check.ps1 -Rect 60,160,180,240 -InkFloor 4000
param([string]$Board = '192.168.31.98', [int]$SshPort = 2222, [string]$Key = 'retained\backups\usb-dev-key\dev2',
      [string]$Tag = 'widgethost', [string]$Rect = '60,160,180,240', [int]$InkFloor = 4000,
      [string]$OutDir = 'out\shots', [string]$Log = '')
$ErrorActionPreference = 'Continue'
Set-Location (Join-Path $PSScriptRoot '..\..')
$UKH = '-oUserKnownHostsFile=' + $env:TEMP + '\piano-known-hosts'
$KH = $env:TEMP + '\piano-known-hosts'
$SSH = @('-n','-p',"$SshPort",'-i',$Key,'-o','StrictHostKeyChecking=no',$UKH,'-o','BatchMode=yes','-o','LogLevel=ERROR','-o','ConnectTimeout=10','-o','ServerAliveInterval=5','-o','ServerAliveCountMax=2')
if (-not $Log) { $Log = 'logs\' + $Tag + '-widget-host.log' }
function L([string]$m) { $line = (Get-Date -Format 'HH:mm:ss') + ' | ' + $m; Add-Content -Path $Log -Value $line; $line }
function SH([string]$c) { ((& ssh @SSH ('root@' + $Board) $c 2>&1) | ForEach-Object { "$_" }) }
if ((SH 'echo WH_UP') -notmatch 'WH_UP') { L 'FAIL: the board does not answer ssh'; exit 2 }
$hosts = (SH 'printf "renderer=%s chronod=%s host=%s\n" $(pgrep -x WidgetRenderer | wc -l) $(pgrep -x chronod | wc -l) $(pgrep -x NotificationCenter | wc -l)') -join ' '
L ('hosts: ' + $hosts.Trim())
if (-not (Test-Path $OutDir)) { New-Item -ItemType Directory -Path $OutDir | Out-Null }
$shot = Join-Path $OutDir ($Tag + '-desktop.png')
$remote = '/tmp/' + $Tag + '.png'
L ('shot: ' + ((SH ('/usr/local/bin/gop-shot ' + $remote)) -join ' '))
& scp -i $Key -P $SshPort -o StrictHostKeyChecking=no -oUserKnownHostsFile=$KH ('root@' + $Board + ':' + $remote) $shot 2>&1 | Out-Null
if (-not (Test-Path $shot)) { L 'FAIL: no panel shot'; exit 5 }
$ink = (& python tooling\native\widget-ink.py $shot --rect $Rect 2>&1) -join ' '
L ('ink in ' + $Rect + ': ' + $ink)
$renderer = ($hosts -match 'renderer=\s*0') -eq $false
$hasink = ([regex]::Match($ink, 'ink[^0-9]*(\d+)').Groups[1].Value)
if (-not $hasink) { $hasink = '0' }
if (-not $renderer) { L 'verdict: NO CONTENT HOST - WidgetRenderer is not running, so the plate can only show ChronoCore placeholder art' }
elseif ([int]$hasink -lt $InkFloor) { L ('verdict: host alive, ink ' + $hasink + ' under ' + $InkFloor + ' - the content is painted somewhere and does not reach the panel') }
else { L ('verdict: host alive and ink ' + $hasink + ' - the widget content is on the panel') }
