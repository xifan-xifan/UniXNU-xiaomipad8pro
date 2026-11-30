# Finish the ul39 acceptance where overnight-suite stopped, without anyone watching.
# The suite lost the tablet mid second-switch-to-android (see the 2026-11-30 result file about the three cold boots),
# so phase A waits for the tablet to reappear on any of the three paths, phase B gets it back onto macOS and records the
# slot bits either way, and phases C-F run the legs that never ran: a marker census across the stall, the second full
# HyperOS round trip carrying the earlier markers as expectations, the mid-write hard reset, and the daily instruments.
#   tooling/native/finish-ul39.ps1 [-WaitMinutes 240] [-Board 192.168.31.98] [-SkipHard] [-Audio]
param([int]$WaitMinutes = 240, [int]$GiveUpMinutes = 25, [string]$Board = '192.168.31.98', [int]$SshPort = 2222,
      [switch]$SkipHard, [switch]$Audio)
. (Join-Path $PSScriptRoot 'sha256.ps1')
$ErrorActionPreference = 'Continue'
$D = Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
Set-Location $D

# One chain at a time. The re-arm watcher and a hand start can overlap, and two chains would flash boot_a twice and
# fight over the same serial port, so a second instance leaves without touching anything.
$script:ChainLock = New-Object System.Threading.Mutex($false, 'Local\piano-finish-ul39-chain')
if (-not $script:ChainLock.WaitOne(0)) {
  Write-Output 'another finish-ul39 chain holds the lock; this one exits without touching anything'
  exit 0
}
$PS = 'C:\WINDOWS\System32\WindowsPowerShell\v1.0\powershell.exe'
$PT = Join-Path $D 'out\pt33\platform-tools'
$F = Join-Path $PT 'fastboot.exe'
$A = Join-Path $PT 'adb.exe'
$SERIAL = '7ccdd855'
# PIANO_MACOS_BOOT_A names the macOS-side boot image when the installed set is the combined selector one:
# that image boots macOS by default and HyperOS on a one-shot flag, so the PC-side path keeps its meaning
# instead of trading the selector away.
$MAC_IMG = if ($env:PIANO_MACOS_BOOT_A) { if ([IO.Path]::IsPathRooted($env:PIANO_MACOS_BOOT_A)) { $env:PIANO_MACOS_BOOT_A } else { Join-Path $D $env:PIANO_MACOS_BOOT_A } } else { Join-Path $D 'out\persistent\boot-piano-macos-persistent-v6-sealed.img' }
$MAC_SHA = 'df6d5a18f27054e69a394810e2b4d3452818d428cbed8795ea0b11641c5b1f30'
$AND_MD5 = '85dbefa32d9327eed1d91e264422a19e'
$EXPECT = @('ul39-cold1.txt=c4f90f84339660fb6733d84fc9465513', 'ul39-cold2.txt=80035ce0ffd8b1adfca7a6924872ce7f',
            'ul39-cold3.txt=377d926e9e23b4f55b813d6c967008f7')
$log = Join-Path $D 'logs\ul39-finish.log'
function L([string]$m) { Add-Content -Path $log -Value ((Get-Date -Format 'HH:mm:ss') + ' | ' + $m) }
function Flat([string]$s) { return ($s -replace "\s+", ' ').Trim() }
function OneLeg([string]$file, [string[]]$argv_) {
  & $PS -NoProfile -ExecutionPolicy Bypass -File $file @argv_ 2>&1 |
    ForEach-Object { Add-Content -Path $log -Encoding ascii -Value ('    ' + (($_ -replace '\s+', ' '))) }
  return $LASTEXITCODE
}
function Getvar([string]$v) { return (Flat ((& $F -s $SERIAL getvar $v 2>&1) | Out-String)) }
function Probe-Board([string]$ip, [int]$port) {
  # A 3.5 h stall in phase A (2026-11-30, pid 86936: no child process, every thread waiting, board visible on adb but
  # never logged) points at Test-Connection sitting inside a CIM job that never returns. A bounded TCP connect answers
  # the same question and cannot outlive its timeout.
  $c = New-Object Net.Sockets.TcpClient
  try { $r = $c.BeginConnect($ip, $port, $null, $null)
        if ($r.AsyncWaitHandle.WaitOne(1500)) { try { $c.EndConnect($r) } catch {} ; $c.Close(); return $true }
        try { $c.Close() } catch {} ; return $false } catch { return $false }
}
$fail = 0
L ('=== finish ul39 start (wait ' + $WaitMinutes + ' min, board ' + $Board + ', hard=' + (-not $SkipHard) + ', audio=' + [bool]$Audio + ')')

# A. Wait for the tablet, logging each distinct visibility state once.
$end = (Get-Date).AddMinutes($WaitMinutes); $seen = @{}; $where = ''; $giveup = (Get-Date).AddMinutes([Math]::Min($GiveUpMinutes, $WaitMinutes)); $aBeat = (Get-Date).AddMinutes(5)
while ((Get-Date) -lt $end) {
  $fb = ((Flat ((& $F devices 2>&1) | Out-String)) -match $SERIAL)
# Flat() collapses every run of whitespace to one space, so the tab in `7ccdd855\tdevice` is gone before the match: this pattern never fired and phase A sat blind while the tablet was on adb (2026-11-30). Match the flattened form instead.
  $ab = ((Flat ((& $A devices 2>&1) | Out-String)) -match "$SERIAL device")
  $sh = Probe-Board $Board $SshPort
  $key = 'visible: fastboot=' + $fb + ' adb=' + $ab + ' ssh=' + $sh
  if (-not $seen.ContainsKey($key)) { L $key; $seen[$key] = 1 }
  if ((Get-Date) -gt $aBeat) { L ('A: still waiting, ' + $key); $aBeat = (Get-Date).AddMinutes(5) }
  if ($fb) { $where = 'fastboot'; break }
  if ($ab) { $where = 'adb'; break }
  if ($sh) { $where = 'ssh'; break }
  if (-not $where -and (Get-Date) -gt $giveup) { L ('A: nothing answered for ' + $GiveUpMinutes + ' min on fastboot, adb or ssh - the tablet is powered off and a power-key hold is the only way back'); L '=== finish ul39 ended with the tablet powered off ==='; exit 4 }
  Start-Sleep -Seconds 5
}
if (-not $where) { L 'A: still invisible after the wait; the tablet side needs eyes or a power-key hold'; L '=== finish ul39 ended without a tablet ==='; exit 2 }
L ('A: tablet answers on ' + $where)

# B. Back onto macOS with the slot bits recorded before and after and the image identity pinned.
if ($where -eq 'fastboot') {
  L ('B: slot before: ' + (Getvar 'slot-successful:a') + ' :: ' + (Getvar 'slot-unbootable:a') + ' :: ' + (Getvar 'slot-retry-count:a'))
  L ('B: slot refreshed: ' + (Flat ((& $F -s $SERIAL --set-active=a 2>&1) | Out-String)))
  $got = (Get-Sha256Lower -Path $MAC_IMG)
  if ($got -ne $MAC_SHA) { L ('B: ABORT image sha ' + $got + ' is not the pinned ' + $MAC_SHA); exit 3 }
  L ('B: flash boot_a macos: ' + (Flat ((& $F -s $SERIAL flash boot_a $MAC_IMG 2>&1) | Out-String)))
  L ('B: reboot: ' + (Flat ((& $F -s $SERIAL reboot 2>&1) | Out-String)))
  Start-Sleep -Seconds 90
}
if ($where -eq 'adb') {
  L 'B: HyperOS answered; identity and the first android marker are read back before boot_a is touched'
  $ar = & D:\python3\python.exe (Join-Path $D 'tooling\native\android-round.py') --read ul39-sw1-android --expect-md5 $AND_MD5 --write ul39-fix-android --boot-wait 120 2>&1
  $ar | ForEach-Object { L ('    ' + ($_ -replace '\s+', ' ')) }
  if ($LASTEXITCODE) { L 'B: android identity or marker read failed'; $fail++ }
  $rc = OneLeg (Join-Path $D 'tooling\native\switch-round.ps1') @('-To', 'macos', '-WriteMarker', 'ul39-fix1-macos', '-Note', 'ul39 recovery onto macos')
  L ('B: switch to macos exit=' + $rc); if ($rc) { $fail++ }
}

# C. Marker census: every macOS marker written earlier on ul39 must still read back byte-identical.
$rc = OneLeg (Join-Path $D 'tooling\native\wifi-verify.ps1') @('-Marker', 'ul39-census', '-ExpectMd5', ($EXPECT -join ','), '-Note', 'census after the stall', '-Port', "$SshPort")
L ('C: census exit=' + $rc); if ($rc) { $fail++ }

# D. The second full round trip, carrying the earlier markers on both sides.
# The HyperOS half of the second round trip uses the same tool as round 1, because its log is what the acceptance table
# reads for the switch to HyperOS row; android-boot-timeline only times a boot that already happened.
$rc = OneLeg (Join-Path $D 'tooling\native\switch-round.ps1') @('-To', 'android', '-ReadMarker', 'ul39-sw1-android', '-ExpectMd5', $AND_MD5, '-WriteMarker', 'ul39-sw2-android', '-Note', 'ul39 second trip to android')
L ('D: sw2 android exit=' + $rc); if ($rc) { $fail++ }
$rc = OneLeg (Join-Path $D 'tooling\native\switch-round.ps1') @('-To', 'macos', '-WriteMarker', 'ul39-sw2-macos', '-ExpectMd5List', $EXPECT, '-Note', 'ul39 second trip back to macos')
L ('D: sw2 macos exit=' + $rc); if ($rc) { $fail++ }

# E. Hard reset while a write is in flight.
if (-not $SkipHard) {
  $rc = OneLeg (Join-Path $D 'tooling\native\hard-reset-round.ps1') @('-Marker', 'ul39-hard1', '-Dirty', '-Board', $Board, '-SshPort', "$SshPort")
  L ('E: hard reset exit=' + $rc); if ($rc) { $fail++ }
}

# F. Daily instruments; the audio leg inside its own window, plus the class A (passd) qualification.
$argv_d = @('-Tag', 'ul39f', '-Board', $Board, '-SshPort', "$SshPort")
if ($Audio) { $argv_d += '-Audio' }
$rc = OneLeg (Join-Path $D 'tooling\native\daily-checks.ps1') $argv_d
L ('F: daily checks exit=' + $rc); if ($rc) { $fail++ }
# F2. The two legs that make sound are held to 09:00-22:00 by daily-checks.ps1. A tablet that answers at 23:00 must not end the
# acceptance with those legs recorded as skipped, so when this run hit the guard, wait for the window to open and run them once
# more under a fresh tag; the acceptance row reads whichever ul39 daily log holds the line.
$defer = @(Select-String -Path (Join-Path $D 'logs\ul39f-daily.log') -Pattern 'SKIPPED outside 09:00-22:00' -ErrorAction SilentlyContinue)
if ($defer.Count -gt 0) {
  $next = (Get-Date).Date.AddHours(9)
  if ((Get-Date) -ge $next) { $next = $next.AddDays(1) }
  $until = (Get-Date).AddHours(14)
  L ('F2: ' + $defer.Count + ' leg(s) hit the sound window guard; next opening ' + $next.ToString('MM-dd HH:mm'))
  $beat = 0
  while ((Get-Date) -lt $next -and (Get-Date) -lt $until) {
    Start-Sleep -Seconds 60; $beat++
    if (($beat % 30) -eq 0) { L ('F2: still waiting, ' + [int]($next - (Get-Date)).TotalMinutes + ' min to the window, ssh=' + (Probe-Board $Board $SshPort)) }
  }
  if ((Get-Date) -ge $next) {
    $rc = OneLeg (Join-Path $D 'tooling\native\daily-checks.ps1') @('-Tag', 'ul39g', '-Board', $Board, '-SshPort', "$SshPort", '-Audio')
    L ('F2: daily checks inside the window exit=' + $rc); if ($rc) { $fail++ }
  } else { L 'F2: the window did not open inside the 14 h budget; the two sound legs stay as first logged' }
}

# G. Regenerate the acceptance record from the logs so the requirement table reflects what just ran.
$rc = OneLeg (Join-Path $D 'tooling\native\acceptance-summary.ps1') @('-Prefix', 'ul39', '-Set', 'ul39-120')
L ('G: acceptance summary exit=' + $rc); if ($rc) { $fail++ }
L ('=== finish ul39 done, failures=' + $fail + ' ===')
exit $fail
