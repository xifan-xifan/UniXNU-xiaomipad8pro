# Objective touch-axis check: a page whose window title carries the pointer's own coordinates, so the direction is read
# off the title instead of off a person's judgement. Tap near the top edge, run with -Note top; tap near the bottom edge,
# run with -Note bottom. The page reports clientX/clientY as a percentage of the window, so no display geometry is assumed.
param([string]$Key = 'retained\backups\usb-dev-key\dev2', [string]$Board = '169.254.80.2', [string]$Note = 'idle', [switch]$SkipOpen)
$ErrorActionPreference = 'Continue'
Set-Location $PSScriptRoot\..\..
function Str($b) { ($b | ForEach-Object { "$_" }) -join ' ' }
function Board($c) { Str (& ssh -p 2222 -i $Key -o StrictHostKeyChecking=no -o UserKnownHostsFile=NUL -o BatchMode=yes -o LogLevel=ERROR -o ConnectTimeout=10 -o ServerAliveInterval=5 -o ServerAliveCountMax=3 "root@$Board" $c 2>&1) }
$se = '''with timeout of 8 seconds'' -e ''tell application "System Events" to get name of window 1 of process "Safari"'' -e ''end timeout'''
if (-not $SkipOpen) {
  $html = '<!doctype html><meta charset=utf-8><title>AX start</title><body style="margin:0;font:20px -apple-system"><div id=t style="padding:24px">tap the glass, then re-run the probe</div><script>function upd(e){var px=Math.round(100*e.clientX/innerWidth),py=Math.round(100*e.clientY/innerHeight);document.title="AX x"+px+" y"+py;}addEventListener("mousemove",upd);addEventListener("mousedown",upd);addEventListener("touchmove",upd);addEventListener("touchstart",upd);</script>'
  $tmp = Join-Path $env:TEMP 'piano-axis.html'
  [IO.File]::WriteAllText($tmp, $html)
  Get-Content $tmp -Raw | Board 'cat > /Users/Shared/axis.html' | Out-Null
  Write-Output ('page staged: ' + (Board 'wc -c /Users/Shared/axis.html'))
  Write-Output ('opened: ' + (Board 'launchctl asuser 501 open file:///Users/Shared/axis.html'))
  Start-Sleep -Seconds 8
}
Write-Output ("title [$Note]: " + (Board "launchctl asuser 501 osascript -e $se"))