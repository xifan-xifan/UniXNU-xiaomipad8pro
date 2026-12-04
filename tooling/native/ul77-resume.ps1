# ul76-hold.img went onto the medium carrying a trust cache whose module offsets were four bytes late (root cause and fix in
# f91f57c4), and after that image booted the tablet answered on nothing: no fastboot, no console, no ssh. ul77-hold.img is the
# ul75 line with a cache that walks module by module and trusts both the bundle already on Data (d9d2f97d) and the 0014 one
# (0a382abc), so the ESP is the thing that has to change before anything else in this round can be measured.
# This waits for the tablet on any channel, writes ul77 first, and only then pushes the bundle - no key presses, no operator step.
#   tooling/native/ul77-resume.ps1                     # wait up to 8 h for the tablet to appear
#   tooling/native/ul77-resume.ps1 -WaitMinutes 20
param([int]$WaitMinutes=480,[string]$Id='7ccdd855',[string]$Board='192.168.31.98',[int]$SshPort=2222,
      [string]$ESP='ul77-hold.img',[string]$Expect='44fb40b879651bf541edb6864160625db76321d03e0c7b96ddab5cf953450600',
      [string]$Tag='ul77hold',[string]$Stage='out\metal-stage\ul76',
      [string]$PluginSha='0e15d59ae23fb5c0a2a27c4094f4c4a849693277c8fbc364b8b3eef4cd12f964',
      [string]$PluginCD='0a382abcac9ab05df529130822a7c2f0e17f1f59',[string]$LogName='logs\ul77-resume.log',[switch]$NoChecks,[switch]$NoWrite)
. (Join-Path $PSScriptRoot 'board-up.ps1')
$ErrorActionPreference='Continue'
$D=Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
$KEY=Join-Path $D 'retained\backups\usb-dev-key\dev2'
$KH=Join-Path $env:TEMP 'piano-known-hosts'
$F=Join-Path $D 'out\pt33\platform-tools\fastboot.exe'
$LOG=Join-Path $D $LogName
Set-Location $D
function L([string]$m){$l=(Get-Date -Format 'HH:mm:ss')+' | '+$m; Add-Content -Path $LOG -Value $l; Write-Output $l}
function Str($b){($b|ForEach-Object{"$_"}) -join ' '}
function SH([string]$s){
  $b64=[Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes(($s -replace "`r",'')))
  (Str (& ssh -p $SshPort -i $KEY -o StrictHostKeyChecking=no -o UserKnownHostsFile=$KH -o BatchMode=yes -o LogLevel=ERROR -o ConnectTimeout=6 -o ServerAliveInterval=5 -o ServerAliveCountMax=2 "root@$Board" ('printf %s '+$b64+' | base64 -D | sh') 2>&1))
}
function Fb(){ (Str (& $F devices 2>&1)) -match $Id }
function ComCount(){ @([System.IO.Ports.SerialPort]::GetPortNames()).Count }
L ('resume: watching for ' + $Id + ' / ' + $Board + ' for ' + $WaitMinutes + ' min, ESP ' + $ESP + ' ' + $Expect.Substring(0,16))
$deadline=(Get-Date).AddMinutes($WaitMinutes); $mode=''
while((Get-Date) -lt $deadline){
  if(Fb){ $mode='fastboot'; break }
  if((SH $script:UpMarkerAsk) -match $script:UpPattern){ $mode='macos'; break }
  Start-Sleep 20
}
if(-not $mode){ L 'STOP: the tablet never came back on USB or Wi-Fi'; exit 1 }
L ('the tablet is in ' + $mode + ', console ports ' + (ComCount))
if(-not $NoWrite){
  if($mode -eq 'macos' -and (ComCount) -eq 0){
    L 'macOS answers ssh but there is no console, so phase 2 cannot ask ABL for fastboot; waiting for the console to appear'
    $e=(Get-Date).AddMinutes(20); $seen=$false
    while((Get-Date) -lt $e){ if((ComCount) -gt 0){ $seen=$true; break }; Start-Sleep 15 }
    if(-not $seen){ L 'STOP: in macOS with no console and no fastboot, nothing can take the ESP write without a key press'; exit 6 }
    L ('console is back with ' + (ComCount) + ' port(s)')
  }
  if($mode -eq 'fastboot'){
    & tooling\native\esp-write-round.ps1 -ESP $ESP -Expect $Expect -Tag $Tag -FromAbl
  } else {
    & tooling\native\esp-write-round.ps1 -ESP $ESP -Expect $Expect -Tag $Tag
  }
  $rc=$LASTEXITCODE
  L ('esp-write-round exit=' + $rc)
  if($rc -ne 0){ L ('STOP: the ESP write stopped at exit ' + $rc + '; not rebooting again on a guess'); exit 2 }
  L ($ESP + ' is on the medium and read back, and phase 4 saw the desktop')
}
$hold=(SH 'sysctl -n machdep.piano_gpu_hold 2>/dev/null')
if(-not $hold){ L 'STOP: machdep.piano_gpu_hold is missing, so this boot is not the ul77 line; not pushing a bundle its cache would not trust'; exit 5 }
L ('hold before the bundle: ' + $hold)
$cd=(SH 'codesign -dvvv /Library/GPUBundles/NativeAdrenoMetal.bundle/Contents/MacOS/NativeAdrenoMetal 2>&1 | sed -n s/^CDHash=//p')
L ('plugin on Data: CDHash ' + $cd)
if($cd -match [regex]::Escape($PluginCD.Substring(0,12))){ L 'the bundle on Data is already the 0014 one; skipping the swap' }
else{
  L 'pushing the 0014 bundle (metal-bundle-swap proves every file, reboots and reads the swap back)'
  & tooling\native\metal-bundle-swap.ps1 -StageDir $Stage -Expect ('NativeAdrenoMetal=' + $PluginSha) -ExpectCDHash $PluginCD -Tag ($Tag + 'bundle')
  L ('metal-bundle-swap exit=' + $LASTEXITCODE)
  if($LASTEXITCODE -ne 0){ L 'STOP: the swap refused or the board did not come back on the new bundle'; exit 3 }
}
$e=(Get-Date).AddSeconds(900); $up=$false
while((Get-Date) -lt $e){ if((SH $script:UpMarkerAsk) -match $script:UpPattern){ $up=$true; break }; Start-Sleep 10 }
if(-not $up){ L 'STOP: no ssh after the bundle boot'; exit 4 }
L ('boot after the bundle: ' + (SH 'sysctl -n kern.boottime'))
for($i=1;$i -le 6;$i++){
  $h=(SH 'sysctl -n machdep.piano_gpu_hold')
  L ('hold: ' + $h)
  if($h -match '([1-9][0-9]*) ticket'){ break }
  Start-Sleep 20
}
L ('hold log lines: ' + (SH 'log show --style compact --last 10m --predicate "eventMessage CONTAINS \"display holds\"" 2>&1 | grep -c "display holds"'))
L ('display after: ' + ((SH 'sysctl -n machdep.piano_dpu_snapshot 2>&1 | head -1 | cut -c1-160') -replace "`r?`n",' '))
if(-not $NoChecks){
  L ('daily-checks -Tag ' + $Tag)
  & tooling\native\daily-checks.ps1 -Tag $Tag
  L ('daily-checks exit=' + $LASTEXITCODE)
}
L 'done'
