# One OS switch decided on the tablet itself, over the selector's SDAM boot flag: no fastboot from the PC, no key press.
#   tooling/native/device-switch-round.ps1 -Direction android -Tag ul42 -WriteMarker ul42-dv1-android
#   tooling/native/device-switch-round.ps1 -Direction macos   -Tag ul42 -ReadMarker ul42-dv1-android -ExpectMd5 <md5>
# macOS side: /Users/piano/Desktop/<marker>.txt, root ssh on 2222. HyperOS side: /data/local/tmp/<marker>.txt over adb.
# The flag itself goes through tooling/switch/bootflag.sh with PIANO_BOOTFLAG_BACKEND=sysctl, which needs the installed
# entry to carry piano-bootflag-write=1 (the ul41/ul42 ADT tail does); the kext applies the request and reads it back.
param([Parameter(Mandatory=$true)][ValidateSet('android','macos')][string]$Direction,
      [string]$WriteMarker='', [string]$ReadMarker='', [string]$ExpectMd5='',
      [string]$Tag='dv', [string]$Board='192.168.31.98', [int]$WaitAndroid=420, [int]$WaitMacos=700)
Set-Location (Join-Path $PSScriptRoot '..\..')
$LOG = "logs\device-switch-$Tag-$Direction-$(Get-Date -Format 'HHmmss').log"
function L([string]$m) { $line = (Get-Date -Format 'HH:mm:ss') + ' | ' + $m; Add-Content -Path $LOG -Value $line; $line }
$ID = '7ccdd855'; $KEY = 'retained\backups\usb-dev-key\dev2'
$A = "out\pt33\platform-tools\adb.exe"
function Str($b) { ($b | ForEach-Object { "$_" }) -join ' ' }
function Board($c) { Str (& ssh -p 2222 -i $KEY -o StrictHostKeyChecking=no -o UserKnownHostsFile=NUL -o BatchMode=yes -o LogLevel=ERROR -o ConnectTimeout=12 root@$Board $c 2>&1) }
function MacUp([int]$lim) { $e = (Get-Date).AddSeconds($lim); while ((Get-Date) -lt $e) { if ((Board 'echo up') -match 'up') { return $true }; Start-Sleep 5 } ; return $false }
function AdbText { (Str (& $A devices 2>&1)) }
function AdbUp([int]$lim) { $e = (Get-Date).AddSeconds($lim); while ((Get-Date) -lt $e) { if ((AdbText) -match "(?m)^$ID\s+device") { return $true }; Start-Sleep 4 } ; return $false }
function Ash($c) { Str (& $A -s $ID shell $c 2>&1) }
function MacMd5([string]$name) { Board ("md5 -q /Users/piano/Desktop/" + $name + ".txt 2>&1") }
function AndMd5([string]$name) { (Ash ("md5sum /data/local/tmp/" + $name + ".txt")) -replace ' .*','' }

if ($Direction -eq 'android') {
  if (-not (MacUp 240)) { L 'FAIL: no macOS shell to ask'; exit 1 }
  L ('from macOS boottime: ' + (Board 'sysctl -n kern.boottime'))
  if ($ReadMarker) { $got = MacMd5 $ReadMarker; L ('read back ' + $ReadMarker + ': ' + $got); if ($ExpectMd5 -and $got -notmatch [regex]::Escape($ExpectMd5)) { L 'FAIL: macOS marker changed'; exit 2 } }
  if ($WriteMarker) { L ('marker written: ' + (Board ('printf "PIANO-' + $Tag + '-' + $WriteMarker + ' " > /Users/piano/Desktop/' + $WriteMarker + '.txt; date -u +"%Y-%m-%d_%H:%M:%S" >> /Users/piano/Desktop/' + $WriteMarker + '.txt; sync; md5 -q /Users/piano/Desktop/' + $WriteMarker + '.txt'))) }
  L 'staging bootflag.sh on the unit'
  & scp -P 2222 -i $KEY -o StrictHostKeyChecking=no -o UserKnownHostsFile=NUL -o BatchMode=yes -o LogLevel=ERROR tooling\switch\bootflag.sh ("root@" + $Board + ":/Users/Shared/bootflag.sh") 2>&1 | Out-Null
  L ('flag before: ' + (Board 'PIANO_BOOTFLAG_BACKEND=sysctl sh /Users/Shared/bootflag.sh show 2>&1'))
  L ('request once-android: ' + (Board 'PIANO_BOOTFLAG_BACKEND=sysctl sh /Users/Shared/bootflag.sh once-android 2>&1'))
  L ('flag after: ' + (Board 'PIANO_BOOTFLAG_BACKEND=sysctl sh /Users/Shared/bootflag.sh show 2>&1'))
  L ('flush: ' + (Board 'sync; sysctl -n machdep.piano_data_io 2>&1 | tr -s "\n" " "'))
  L 'rebooting macOS; the selector on the tablet decides'
  & ssh -p 2222 -i $KEY -o StrictHostKeyChecking=no -o UserKnownHostsFile=NUL -o BatchMode=yes -o LogLevel=ERROR -o ConnectTimeout=12 root@$Board 'shutdown -r now' 2>&1 | Out-Null
  if (-not (AdbUp $WaitAndroid)) { L 'FAIL: HyperOS did not come up, the flag did not reach the selector'; exit 3 }
  Start-Sleep 15
  L ('boot_completed=' + (Ash 'getprop sys.boot_completed'))
  L ('prop ro.build.version.incremental = ' + (Ash 'getprop ro.build.version.incremental'))
  L ('prop ro.boot.slot_suffix = ' + (Ash 'getprop ro.boot.slot_suffix'))
} else {
  if (-not (AdbUp 240)) { L 'FAIL: no adb to ask HyperOS'; exit 1 }
  L ('from HyperOS: ' + (Ash 'getprop ro.build.version.incremental'))
  if ($ReadMarker) { $got = AndMd5 $ReadMarker; L ('read back ' + $ReadMarker + ': ' + $got); if ($ExpectMd5 -and $got -notmatch [regex]::Escape($ExpectMd5)) { L 'FAIL: HyperOS marker changed'; exit 2 } }
  $stamp = Get-Date -Format 'yyyy-MM-dd_HH:mm:ss'
  if ($WriteMarker) { Ash ('printf "PIANO-' + $Tag + '-' + $WriteMarker + ' ' + $stamp + '\n" > /data/local/tmp/' + $WriteMarker + '.txt'); L ('marker written: ' + (AndMd5 $WriteMarker)) }
  L 'rebooting HyperOS; the one-shot is spent, the selector defaults to macOS'
  Ash 'reboot' | Out-Null
  if (-not (MacUp $WaitMacos)) { L 'FAIL: macOS did not come back'; exit 4 }
  L ('macOS back at: ' + (Board 'sysctl -n kern.boottime'))
  L ('flag now: ' + (Board 'sysctl -n machdep.piano_bootflag 2>&1'))
}
if ($Direction -eq 'android' -and $WriteMarker) { L ('markers on HyperOS: ' + ((Ash 'ls /data/local/tmp | grep ' + $Tag + ' | head -4') -replace '\s+',' ')) }
L 'done'
