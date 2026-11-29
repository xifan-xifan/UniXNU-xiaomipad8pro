# Safari as a daily-use check: launch it in the owner's GUI session and read back the front document.
# Default target is a local plist: the Wi-Fi association on this board still ends in a deauthentication, so the
# network case is opt-in with -Url and judged together with PianoWifi's receive counters.
param([string]$Key = 'retained\backups\usb-dev-key\dev2', [string]$Board = '169.254.80.2',
      [string]$Url = '', [int]$WaitSeconds = 25, [switch]$Quit)
$ErrorActionPreference = 'Continue'
Set-Location $PSScriptRoot\..\..
function Str($b) { ($b | ForEach-Object { "$_" }) -join ' ' }
function Board($c) { Str (& ssh -p 2222 -i $Key -o StrictHostKeyChecking=no -o UserKnownHostsFile=NUL -o BatchMode=yes -o LogLevel=ERROR -o ConnectTimeout=10 -o ServerAliveInterval=5 -o ServerAliveCountMax=3 "root@$Board" $c 2>&1) }
function Oa([string]$script) { "launchctl asuser 501 osascript -e '" + ($script -replace "'", "'\\''") + "'" }
$target = if ($Url) { "'" + $Url + "'" } else { "'file:///System/Library/CoreServices/About This Mac.plist'" }
Write-Output ('open: ' + (Board ("launchctl asuser 501 open $target")))
Start-Sleep -Seconds $WaitSeconds
Write-Output ('running: ' + (Board (Oa 'tell application "System Events" to count (every process whose name is "Safari")')))
Write-Output ('windows: ' + (Board (Oa 'tell application "Safari" to count windows')))
Write-Output ('front document: ' + (Board (Oa 'tell application "Safari" to if it is running then return (name of front document) & "|" & (URL of front document)')))
Write-Output ('web content processes: ' + (Board 'pgrep -f WebContent | wc -l'))
if ($Quit) { Write-Output ('quit: ' + (Board (Oa 'tell application "Safari" to quit'))) }