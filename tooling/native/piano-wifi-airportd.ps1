# Keep Apple's airportd off the native Wi-Fi join, put it back, or grade the boot that is running.
#
# Why this exists: on piano the join that works is ours (the kernel ladder plus
# /usr/local/libexec/piano-wifi-supplicant), and airportd's presence kills it. With airportd running the
# power handover arrives ~6 s into level 7 and cancels the ladder (PianoWifi.cpp:4676/4686 cancels a join
# whose owner is not native), which reads machdep.piano_wifi_tx_stats submitted=0 and en0 status: inactive.
# With airportd disabled the same image joins by itself: 2026-12-08 06:13 boot, en0 192.168.31.98 active,
# gateway 192.168.31.1 answered, https=200, tx acked=2361 (docs/drivers/wifi.md,
# docs/results-2026-12-08-airportd-off-is-what-lets-our-own-supplicant-join.md).
#
# The override lives in /var/db/com.apple.xpc.launchd/disabled.plist, i.e. on Data: it survives an ESP
# change and a reboot, but not a rebuilt Data. Re-run this with -Mode off after reseeding.
#
#   tooling/native/piano-wifi-airportd.ps1                      # grade the current boot
#   tooling/native/piano-wifi-airportd.ps1 -Mode off            # the fix, and the check after it
#   tooling/native/piano-wifi-airportd.ps1 -Mode on             # rollback: airportd back on the interface
#
# Exit 0 only when the asked-for state holds AND the join works (off: en0 active with an https answer;
# on: whatever airportd manages to do is reported, not graded).
param([ValidateSet('check','off','on')][string]$Mode = 'check', [string]$Board = '', [int]$SshPort = 2222,
      [string]$Tag = 'wifi-airportd', [switch]$Quiet)
$ErrorActionPreference = 'Continue'
Set-Location (Join-Path $PSScriptRoot '..\..')
$KEY = 'retained\backups\usb-dev-key\dev2'
$KH  = Join-Path $env:TEMP 'piano-known-hosts'
$log = "logs\$Tag.log"
function L([string]$m) { $line = (Get-Date -Format 'HH:mm:ss') + ' | ' + $m; Add-Content -Path $log -Value $line; if (-not $Quiet) { $line } }
function Str($b) { ($b | ForEach-Object { "$_" }) -join "`n" }
function Board([string]$c) {
  (Str (& ssh -n -p $SshPort -i $KEY -o StrictHostKeyChecking=no -o UserKnownHostsFile="$KH" -o BatchMode=yes -o LogLevel=ERROR `
        -o ConnectTimeout=15 -o ServerAliveInterval=5 -o ServerAliveCountMax=3 "root@$Board" $c 2>&1))
}
if (-not $Board) {
  $Board = (& "$PSScriptRoot\board-address.ps1" -Address 2>$null | Select-Object -Last 1)
  if (-not $Board) { L 'FAIL-1 no board address: the USB link is not answering on COM6'; "WIFI-AIRPORTD: FAIL no board"; exit 3 }
  L ('board: ' + $Board)
}
$off = 'launchctl disable system/com.apple.airportd; launchctl bootout system/com.apple.airportd 2>&1 | head -2; launchctl print-disabled system 2>/dev/null | grep -c airportd'
$on  = 'launchctl enable system/com.apple.airportd; launchctl bootstrap system /System/Library/LaunchDaemons/com.apple.airportd.plist 2>&1 | head -2; launchctl print-disabled system 2>/dev/null | grep -c airportd'
$state = 'echo DISABLED=$(launchctl print-disabled system 2>/dev/null | grep airportd | grep -c -e disabled -e true); echo PID=$(pgrep -x airportd | head -1); echo BOOT=$(sysctl -n kern.boottime 2>/dev/null)'
L ('mode=' + $Mode + ' board=' + $Board)
if ($Mode -ne 'check') { L (($Mode + ': ' + (Board $(if ($Mode -eq 'off') { $off } else { $on }))) -replace "`n", ' / ') }
$s = Board $state
$disabled = ($s -match 'DISABLED=1')
$apd = [regex]::Match($s, 'PID=(\d+)').Groups[1].Value
L ('state: airportd disabled=' + [int]$disabled + ' pid=' + $(if ($apd) { $apd } else { 'none' }))
$join = Board "ifconfig en0 | grep -E 'inet |status' ; route -n get default 2>&1 | grep -m1 gateway; curl -s -o /dev/null -w 'https=%{http_code}' --max-time 12 https://www.apple.com/library/test/success.html; echo; sysctl -n machdep.piano_wifi_tx_stats 2>&1 | head -1"
$join = $join -replace "`r", ''
L ('join: ' + (($join -split "`n" | Where-Object { $_ -ne '' }) -join ' / '))
$active = ($join -match 'status: active')
$http   = [regex]::Match($join, 'https=(\d+)').Groups[1].Value
$acked  = [int][regex]::Match($join, 'acked=(\d+)').Groups[1].Value
if ($Mode -eq 'off') {
  if ($disabled -and -not $apd -and $active -and $http -eq '200') { "WIFI-AIRPORTD: PASS airportd=disabled en0=active https=200 acked=$acked"; exit 0 }
  "WIFI-AIRPORTD: FAIL disabled=$([int]$disabled) pid=$apd active=$active https=$http acked=$acked"
  if (-not $active) { L 'the join is still not ours: ask for a reboot, the ladder runs once at level 7 and does not rerun in place' }
  exit 1
}
if ($Mode -eq 'on') {
  if (-not $disabled) { "WIFI-AIRPORTD: reverted airportd=enabled pid=$apd (the native join is expected to fail again: docs/drivers/wifi.md)"; exit 0 }
  "WIFI-AIRPORTD: FAIL airportd still disabled"; exit 1
}
if ($disabled -and $active -and $http -eq '200') { "WIFI-AIRPORTD: PASS airportd=disabled en0=active https=200 acked=$acked"; exit 0 }
"WIFI-AIRPORTD: FAIL disabled=$([int]$disabled) active=$active https=$http acked=$acked"; exit 1
