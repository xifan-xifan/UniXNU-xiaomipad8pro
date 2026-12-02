# Boot the ESP that is already installed and use the boot guard's health window to pull the evidence a dead
# WindowServer leaves behind: the crash reports on Data, the hold counters, the binary the bundle directory really
# holds. Nothing is written to the tablet but /var/tmp.
#   tooling/native/ws-crash-probe.ps1 -Tag ul75probe
param([string]$Tag='probe',[string]$Board='192.168.31.98',[int]$SshPort=2222,[int]$WindowSecs=170,[string]$Id='7ccdd855',
      [switch]$NoReboot)
$ErrorActionPreference='Continue'
$D=Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
$KEY=Join-Path $D 'retained\backups\usb-dev-key\dev2'
$KH=Join-Path $env:TEMP 'piano-known-hosts'
$PROBE=(Get-Content -Raw (Join-Path $PSScriptRoot 'assets\ws-probe.sh')) -replace "`r",''
$LOG=Join-Path $D "logs\$Tag-probe.log"
$F='fastboot'
function L([string]$m){$line=(Get-Date -Format 'HH:mm:ss')+' | '+$m; Add-Content -Path $LOG -Value $line; Write-Output $line}
function SH([string]$script){
  $b64=[Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes(($script -replace "`r", '')))
  ((& ssh -p $SshPort -i $KEY -o StrictHostKeyChecking=no -o UserKnownHostsFile=$KH -o BatchMode=yes -o LogLevel=ERROR -o ConnectTimeout=5 -o ServerAliveInterval=5 -o ServerAliveCountMax=1 "root@$Board" ('printf %s ' + $b64 + ' | base64 -D | sh') 2>&1)|Out-String).Trim()
}
Set-Location $D
if(-not $NoReboot){
  L ('rebooting ' + $Id + ' into the installed ESP, window ' + $WindowSecs + ' s')
  & $F -s $Id reboot 2>&1 | Out-Null
}
$deadline=(Get-Date).AddSeconds($WindowSecs+120); $up=$false
while((Get-Date) -lt $deadline){ if((SH 'echo up') -match '^up$'){ $up=$true; break }; Start-Sleep 5 }
if(-not $up){ L 'no ssh before the window closed; the board went back to ABL before sshd'; exit 1 }
L 'ssh is up, probing'
for($i=1;$i -le 6;$i++){
  L ('--- probe ' + $i)
  (SH $PROBE) -split "`n" | ForEach-Object { Add-Content -Path $LOG -Value ('   '+$_) }
  $n=(SH 'ls /Library/Logs/DiagnosticReports 2>/dev/null | egrep -c "WindowServer|panic"')
  L ('   reports matching WindowServer/panic: ' + $n)
  if($n -match '^\s*[1-9]'){
    SH 'cd /Library/Logs/DiagnosticReports && tar czf /var/tmp/wsrep.tgz $(ls | egrep "WindowServer|panic") 2>/dev/null; ls -l /var/tmp/wsrep.tgz'
    & scp -P $SshPort -i $KEY -o StrictHostKeyChecking=no -o UserKnownHostsFile=$KH -o LogLevel=ERROR -q ("root@${Board}:/var/tmp/wsrep.tgz") (Join-Path $D "logs\$Tag-reports.tgz") 2>&1 | Out-Null
    $sz=(Get-Item (Join-Path $D "logs\$Tag-reports.tgz") -ErrorAction SilentlyContinue).Length
    L ('   pulled ' + $sz + ' B of reports')
    break
  }
  Start-Sleep 15
}
L 'done'
