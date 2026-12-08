# Push a rebuilt Metal plugin onto the installed line and prove the boot that follows it, unattended: the file update of
# docs/data-store.md's chosen path (a). The ESP from tooling/k273/recipes/metal-bundle-update.sh carries a trust cache that
# holds the old and the new CDHashes, so either binary loads and `*.prev` is a real way back.
#   tooling/native/metal-bundle-swap.ps1 -StageDir out\metal-stage\ul71 -Expect 'NativeAdrenoMetal=0dfa4c11...' `
#       -ExpectCDHash 6b16e05c7a95f3e60021ab7ef749524a8fa32470 -Tag ul71metal
# Every pushed file is proved by sha256 on the tablet before anything moves, the live plugin's CDHash is proved after the
# swap, and the board is rebooted and waited for. A boot that reaches no healthy desktop returns to ABL by itself (ESP boot guard).
param([Parameter(Mandatory=$true)][string]$StageDir,[Parameter(Mandatory=$true)][string[]]$Expect,
      [Parameter(Mandatory=$true)][string]$ExpectCDHash,[string]$Bundle='/private/var/ngpu/addons/NativeAdrenoMetal.bundle/Contents/MacOS',[string]$Tag='bundle',[string]$Board='192.168.31.98',
      [int]$SshPort=2222,[int]$WaitSecs=900,[string]$Id='7ccdd855',[switch]$NoReboot)
$ErrorActionPreference='Continue'
$D=Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
$KEY=Join-Path $D 'retained\backups\usb-dev-key\dev2'
$LOG=Join-Path $D "logs\$Tag-bundle.log"
$KH=Join-Path $env:TEMP 'piano-known-hosts'
. (Join-Path $PSScriptRoot 'board-follow.ps1')   # every boot picks a new link-local address, so the wait loop must re-resolve it
# The addons bind: the bundle the GPU driver loads is /private/var/ngpu/addons/NativeAdrenoMetal.bundle, shown read-only
# at /System/Library/Extensions (mount: bindfs /private/var/ngpu/addons), so the write and the read-back go to the bind
# source. /Library/GPUBundles is the seed's hidden copy (GPUBundles-seed-hidden) and is not what runs.
$BUNDLE=$Bundle
function L([string]$m){Add-Content -Path $LOG -Value ((Get-Date -Format 'HH:mm:ss')+' | '+$m)}
function Sha([string]$p){$h=[Security.Cryptography.SHA256]::Create();$fs=[IO.File]::OpenRead($p);try{([BitConverter]::ToString($h.ComputeHash($fs))-replace '-','').ToLower()}finally{$fs.Dispose()}}
function SH([string]$script){
  # PowerShell writes CRLF to a native stdin, and the maintenance `sh` then sees a trailing CR on every line, so the
  # script goes over as base64 in the ssh command argument and never touches stdin.
  $b64=[Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes(($script -replace "`r", '')))
  ((& ssh -p $SshPort -i $KEY -o StrictHostKeyChecking=no -o UserKnownHostsFile=$KH -o BatchMode=yes -o LogLevel=ERROR -o ConnectTimeout=6 -o ServerAliveInterval=5 -o ServerAliveCountMax=2 "root@$Board" ('printf %s ' + $b64 + ' | base64 -D | sh') 2>&1)|Out-String).Trim()
}
Set-Location $D
$names=@(); $want=@{}
foreach($e in $Expect){$n,$s=$e.Split('=',2); if(-not $s){L ('FAIL-0 expect ' + $e + ' is not name=sha256');exit 5}
  $names+=$n; $want[$n]=$s.ToLower()}
L ('swap ' + $Tag + ': stage ' + $StageDir + ' (' + ($names -join ', ') + '), plugin CDHash ' + $ExpectCDHash)
foreach($n in $names){$p=Join-Path $StageDir $n
  if(-not (Test-Path $p)){L ('FAIL-0 ' + $n + ' missing in ' + $StageDir);exit 5}
  $g=Sha $p; if($g -ne $want[$n]){L ('FAIL-0 ' + $n + ' sha ' + $g + ', expected ' + $want[$n]);exit 6}}
$pre='for f in ' + ($names -join ' ') + '; do if [ -f ' + $BUNDLE + '/$f ]; then shasum -a 256 ' + $BUNDLE + '/$f; else echo $f-missing; fi; done'
L ('on the tablet before: ' + (((SH $pre) -split "`n") | Where-Object { $_ } | ForEach-Object { $c = $_ -split '\s+' | Where-Object { $_ }; if ($c.Count -gt 1 -and $c[0].Length -ge 12) { $c[1].Split('/')[-1] + '=' + $c[0].Substring(0,12) } else { $_ } }) -join ' ')
$tmp='/var/tmp/' + $Tag + '-bundle'
$null=SH ('rm -rf ' + $tmp + '; mkdir -p ' + $tmp)
foreach($n in $names){
  $o=(& scp -P $SshPort -i $KEY -o StrictHostKeyChecking=no -o UserKnownHostsFile=$KH -o LogLevel=ERROR -q (Join-Path $StageDir $n) ('root@' + $Board + ':' + $tmp + '/' + $n) 2>&1|Out-String).Trim()
  if($LASTEXITCODE -ne 0){L ('FAIL push ' + $n + ': ' + $o);exit 7}
  $g=(SH ('shasum -a 256 ' + $tmp + '/' + $n + ' | cut -c1-64'))
  if($g -ne $want[$n]){L ('FAIL push ' + $n + ': tablet read ' + $g + ', expected ' + $want[$n]);exit 8}
  L ('pushed ' + $n + ' (' + (Get-Item (Join-Path $StageDir $n)).Length + ' B), the tablet reads the same sha256')
}
$cd=(SH ('codesign -dvvv ' + $tmp + '/NativeAdrenoMetal 2>&1 | sed -n "s/^CDHash=//p"'))
if($cd -ne $ExpectCDHash){L ('FAIL-0 pushed plugin CDHash ' + $cd + ', expected ' + $ExpectCDHash + ' (this ESP trust cache would not cover it)');exit 9}
L ('pushed plugin CDHash ' + $cd + ' is the one this ESP trust cache carries')
if($NoReboot){L 'NoReboot: nothing moved';exit 0}
$list=$names -join ' '
$swap='set -e' + "`n" + 'cd ' + $BUNDLE + "`n" +
  'for f in ' + $list + '; do rm -f $f.prev; cp -p $f $f.prev; done' + "`n" +
  'for f in ' + $list + '; do mv -f ' + $tmp + '/$f $f; done' + "`n" +
  'sync' + "`n" +
  'codesign -dvvv NativeAdrenoMetal 2>&1 | sed -n "s/^CDHash=/swapped /p"' -split "`n" | Out-String
L ('moving the new binary into ' + $BUNDLE)
$sw=(SH $swap)
L ('swap: ' + (($sw -split "`n") -join ' | '))
if($sw -notmatch [regex]::Escape($ExpectCDHash)){L ('FAIL swapped CDHash is not ' + $ExpectCDHash);exit 10}
# The boot guard keeps the restart reason at "bootloader" until its own health milestone (piano-boot-guard=180), so a
# reboot taken before that decision parks the NEXT boot in ABL fastboot: the ul79 swap looked like a plugin that never
# booted, while a host fastboot reboot of the same board reached the desktop in 48 s. Let the milestone pass first.
$uptime=0; $until=(Get-Date).AddSeconds(240)
while($uptime -lt 190 -and (Get-Date) -lt $until){
  $up=(SH 'echo $(( $(date +%s) - $(sysctl -n kern.boottime | sed -n "s/.*sec = \([0-9]*\).*/\1/p") ))')
  if($up -match '(\d+)'){ $uptime=[int]$Matches[1] }
  if($uptime -lt 190){ Start-Sleep -Seconds 15 }
}
L ('rebooting into the new plugin at uptime ' + $uptime + ' s, past the guard milestone')
$null=SH 'sync; shutdown -r now'
$FB=Join-Path $D 'out\pt33\platform-tools\fastboot.exe'
$end=(Get-Date).AddSeconds($WaitSecs); $n=0; $rearms=0
while((Get-Date) -lt $end){
  Start-Sleep -Seconds 20; $n++
  $Board = Resolve-LiveBoard $Board $SshPort
  if(-not $answered -and $rearms -lt 3 -and (((& $FB devices 2>&1)|Out-String) -match $Id)){
    $rearms++; L ('the board sits in ABL fastboot ' + $rearms + '/3 after the swap reboot; rebooting it from the host')
    (& $FB -s $Id reboot 2>&1 | Out-Null); Start-Sleep -Seconds 15
  }
  $back=(SH ('codesign -dvvv ' + $BUNDLE + '/NativeAdrenoMetal 2>&1 | sed -n "s/^CDHash=//p"; sysctl -n machdep.piano_gpu_state 2>/dev/null'))
  $answered=[bool]$back -and (($back -join ' ') -notmatch 'connect to host|timed out|refused|No route to host')
  if($back -match [regex]::Escape($ExpectCDHash)){L ('back after ' + ($n*20) + ' s on the new plugin: ' + (($back -split "`n") -join ' | ')); L 'PASS swap'; exit 0}
  if($answered){L ('tablet answered without the plugin line: ' + (($back -split "`n")[0]))}
}
L ('FAIL: no tablet back on the new plugin within ' + $WaitSecs + ' s; ' + $BUNDLE + '/NativeAdrenoMetal.prev is the old binary and this ESP boots it')
exit 11
