# The board left both USB and Wi-Fi mid-round (ESP written and verified as ul76-hold, phase 4 never saw it). This picks the
# round up on its own whenever the tablet comes back, with no key presses and no operator step, and stops rather than
# burning the A/B retry budget twice over.
#   tooling/native/ul76-resume.ps1                 # wait up to 4 h, then finish the ul76 chain
#   tooling/native/ul76-resume.ps1 -WaitMinutes 20
param([int]$WaitMinutes=240,[string]$Id='7ccdd855',[string]$Board='192.168.31.98',[int]$SshPort=2222,
      [string]$ESP='ul76-hold.img',[string]$Expect='cc193c467efb54c776afd2e1bbd0475e73964ec8098b658f7d881f42220f9335',
      [string]$Stage='out\metal-stage\ul76',[string]$PluginSha='0e15d59ae23fb5c0a2a27c4094f4c4a849693277c8fbc364b8b3eef4cd12f964',
      [string]$PluginCD='0a382abcac9ab05df529130822a7c2f0e17f1f59',[switch]$NoChecks)
. (Join-Path $PSScriptRoot 'board-up.ps1')
$ErrorActionPreference='Continue'
$D=Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
$KEY=Join-Path $D 'retained\backups\usb-dev-key\dev2'
$KH=Join-Path $env:TEMP 'piano-known-hosts'
$F=Join-Path $D 'out\pt33\platform-tools\fastboot.exe'
$LOG=Join-Path $D 'logs\ul76-resume.log'
Set-Location $D
function L([string]$m){$l=(Get-Date -Format 'HH:mm:ss')+' | '+$m; Add-Content -Path $LOG -Value $l; Write-Output $l}
function Str($b){($b|ForEach-Object{"$_"}) -join ' '}
function SH([string]$s){
  $b64=[Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes(($s -replace "`r",'')))
  (Str (& ssh -p $SshPort -i $KEY -o StrictHostKeyChecking=no -o UserKnownHostsFile=$KH -o BatchMode=yes -o LogLevel=ERROR -o ConnectTimeout=6 -o ServerAliveInterval=5 -o ServerAliveCountMax=2 "root@$Board" ('printf %s '+$b64+' | base64 -D | sh') 2>&1))
}
function Fb(){ (Str (& $F devices 2>&1)) -match $Id }
L ('resume: watching for ' + $Id + ' / ' + $Board + ' for ' + $WaitMinutes + ' min, ESP ' + $ESP + ' ' + $Expect.Substring(0,16))
$deadline=(Get-Date).AddMinutes($WaitMinutes); $mode=''
while((Get-Date) -lt $deadline){
  if(Fb){ $mode='fastboot'; break }
  if((SH $script:UpMarkerAsk) -match $script:UpPattern){ $mode='macos'; break }
  Start-Sleep 20
}
if(-not $mode){ L 'STOP: the tablet never came back on USB or Wi-Fi'; exit 1 }
L ('the tablet is in ' + $mode)
foreach($v in 'current-slot','slot-retry-count:a','slot-successful:a'){ if($mode -eq 'fastboot'){ L ('pre ' + $v + ' = ' + ((Str (& $F -s $Id getvar $v 2>&1)) -replace ' Finished.*','')) } }
# Reboot even when the tablet was already in macOS: what boots is the ESP that was written and read back as ul76-hold, and the
# bundle swap only lands safely under that cache, so "whatever is running now" is not a state to push a new plugin into.
if($mode -eq 'fastboot'){ & $F -s $Id reboot 2>&1 | Out-Null; L 'rebooted from ABL into the installed ESP' }
else{ $null=SH 'nohup sh -c "sleep 1; reboot" >/dev/null 2>&1 &'; L 'rebooted the running macOS into the installed ESP' }
$e=(Get-Date).AddSeconds(900); $up=$false
while((Get-Date) -lt $e){ if((SH $script:UpMarkerAsk) -match $script:UpPattern){ $up=$true; break }; Start-Sleep 10 }
if(-not $up){ L 'STOP: no ssh 900 s after the reboot; not rebooting again on a guess'; exit 2 }
L ('boot: ' + (SH 'sysctl -n kern.boottime'))
$holdPre = (SH 'sysctl -n machdep.piano_gpu_hold 2>/dev/null')
if(-not $holdPre){ L 'STOP: machdep.piano_gpu_hold is not there, so this boot is not the ul76 line; not pushing a bundle its cache would not trust'; exit 5 }
L ('hold before the bundle: ' + (SH 'sysctl -n machdep.piano_gpu_hold'))
L ('plugin: ' + (SH 'codesign -dvvv /Library/GPUBundles/NativeAdrenoMetal.bundle/Contents/MacOS/NativeAdrenoMetal 2>&1 | sed -n s/^CDHash=//p'))
L ('display: ' + ((SH 'sysctl -n machdep.piano_dpu_snapshot 2>&1 | head -1 | cut -c1-120') -replace '`r?`n',' '))
$cd=(SH 'codesign -dvvv /Library/GPUBundles/NativeAdrenoMetal.bundle/Contents/MacOS/NativeAdrenoMetal 2>&1 | sed -n s/^CDHash=//p')
if($cd -match [regex]::Escape($PluginCD.Substring(0,12))){ L 'the bundle on Data is already the 0014 one; skipping the swap' }
else{
  L 'pushing the 0014 bundle (metal-bundle-swap proves every file and reboots)'
  & tooling\native\metal-bundle-swap.ps1 -StageDir $Stage -Expect ('NativeAdrenoMetal=' + $PluginSha) -ExpectCDHash $PluginCD -Tag ul76bundle
  L ('metal-bundle-swap exit=' + $LASTEXITCODE)
  if($LASTEXITCODE -ne 0){ L 'STOP: the swap refused or the board did not come back on the new bundle'; exit 3 }
}
$e=(Get-Date).AddSeconds(900); $up=$false
while((Get-Date) -lt $e){ if((SH $script:UpMarkerAsk) -match $script:UpPattern){ $up=$true; break }; Start-Sleep 10 }
if(-not $up){ L 'STOP: no ssh after the bundle boot'; exit 4 }
L ('boot after the bundle: ' + (SH 'sysctl -n kern.boottime'))
for($i=1;$i -le 4;$i++){
  $h=(SH 'sysctl -n machdep.piano_gpu_hold')
  L ('hold: ' + $h)
  if($h -match '([1-9][0-9]*) ticket'){ break }
  Start-Sleep 20
}
L ('hold log line: ' + (SH 'log show --style compact --last 8m --predicate "eventMessage CONTAINS \"display holds\"" 2>&1 | grep -c "display holds"'))
L ('display after: ' + ((SH 'sysctl -n machdep.piano_dpu_snapshot 2>&1 | head -1 | cut -c1-120') -replace '`r?`n',' '))
if(-not $NoChecks){
  L 'daily-checks -Tag ul76hold'
  & tooling\native\daily-checks.ps1 -Tag ul76hold
  L ('daily-checks exit=' + $LASTEXITCODE)
}
L 'done'
