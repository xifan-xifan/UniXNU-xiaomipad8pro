# Safari as a daily-use check: open a page in the owner's GUI session and read the window title back.
# Safari on this board does not answer Apple events addressed to itself (-1712 even with `with timeout`), so the title
# comes from System Events, which does answer. Every osascript is wrapped so a refused event returns instead of hanging.
param([string]$Key = 'retained\backups\usb-dev-key\dev2', [string]$Board = '169.254.80.2',
      [string]$Url = 'https://example.com/', [int]$WaitSeconds = 14)
$ErrorActionPreference = 'Continue'
Set-Location $PSScriptRoot\..\..
function Str($b) { ($b | ForEach-Object { "$_" }) -join ' ' }
function Board($c) { Str (& ssh -n -p 2222 -i $Key -o StrictHostKeyChecking=no -o UserKnownHostsFile=$env:TEMP\piano-known-hosts -o BatchMode=yes -o LogLevel=ERROR -o ConnectTimeout=10 -o ServerAliveInterval=5 -o ServerAliveCountMax=3 "root@$Board" $c 2>&1) }
$se = '''with timeout of 8 seconds'' -e ''tell application "System Events" to get name of window 1 of process "Safari"'' -e ''end timeout'''
Write-Output ('open: ' + (Board "launchctl asuser 501 open '$Url'"))
Start-Sleep -Seconds $WaitSeconds
Write-Output ('safari procs: ' + (Board 'pgrep -x Safari | wc -l'))
Write-Output ('web content: ' + (Board 'pgrep -f WebContent | wc -l'))
Write-Output ('window title: ' + (Board "launchctl asuser 501 osascript -e $se"))
Write-Output ('wifi iface: ' + (Board 'ifconfig en0 | head -9'))
Write-Output ('wifi addr: ' + (Board 'ipconfig getifaddr en0'))
Write-Output ('gateway ping: ' + (Board 'ping -c 4 -t 8 $(route -n get default | awk "/gateway/{print \$2}") 2>&1 | tail -2'))
Write-Output ('http: ' + (Board 'curl -s -m 12 -o /dev/null -w "code=%{http_code} bytes=%{size_download} time=%{time_total}\n" http://connectivitycheck.gstatic.com/generate_204'))