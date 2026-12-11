# One OS switch decided on the tablet itself, over the selector's SDAM boot flag: no fastboot from the PC, no key press.
#   tooling/native/device-switch-round.ps1 -Direction android -Tag ul42 -WriteMarker ul42-dv1-android
#   tooling/native/device-switch-round.ps1 -Direction macos   -Tag ul42 -ReadMarker ul42-dv1-android -ExpectMd5 <md5>
# macOS side: /Users/piano/Piano-marks/<marker>.txt, root ssh on 2222. HyperOS side: /data/local/tmp/<marker>.txt over adb.
# The flag itself goes through tooling/switch/bootflag.sh with PIANO_BOOTFLAG_BACKEND=sysctl, which needs the installed
# entry to carry piano-bootflag-write=1 (the ul41/ul42 ADT tail does); the kext applies the request and reads it back.
param([Parameter(Mandatory=$true)][ValidateSet('android','macos')][string]$Direction,
      [string]$WriteMarker='', [string]$ReadMarker='', [string]$ExpectMd5='', [string]$AndReadMarker='', [string]$MacReadMarker='',
      [string]$Tag='dv', [string]$Board='', [string]$ConsolePort='COM5', [switch]$RestartConsole, [int]$WaitAndroid=420, [int]$WaitMacos=700, [int]$WaitGuard=300)
. (Join-Path $PSScriptRoot 'board-up.ps1')
Set-Location (Join-Path $PSScriptRoot '..\..')
$LOG = "logs\device-switch-$Tag-$Direction-$(Get-Date -Format 'HHmmss').log"
function L([string]$m) { $line = (Get-Date -Format 'HH:mm:ss') + ' | ' + $m; Add-Content -Path $LOG -Value $line; $line }
# Empty means "ask": Resolve-Addr below takes the address from the root pipe before the first probe.
$script:Addr = $Board.Trim()
$ID = '7ccdd855'; $KEY = 'retained\backups\usb-dev-key\dev2'
$A = "out\pt33\platform-tools\adb.exe"; $F = "out\pt33\platform-tools\fastboot.exe"
function Str($b) { ($b | ForEach-Object { "$_" }) -join ' ' }
function Board($c) { Str (& ssh -n -p 2222 -i $KEY -o StrictHostKeyChecking=no -o UserKnownHostsFile=$env:TEMP\piano-known-hosts -o BatchMode=yes -o LogLevel=ERROR -o ConnectTimeout=12 root@$script:Addr $c 2>&1) }
# The address a round was started with is usually wrong after a switch: the USB gadget picks a link-local address afresh every
# boot, and the Wi-Fi lease is only there once the ladder has joined (docs/drivers/wifi.md, 2026-12-08). So a failed probe asks
# the root pipe again, the way tooling/native/esp-write-round.ps1 does, instead of waiting the whole limit on one dead address.
function Usb-Ask { (& powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $PSScriptRoot 'board-address.ps1') -Address 2>&1) }
function Usb-Addr($a) {
  (($a | ForEach-Object { "$_" }) | Where-Object { $_ -match '^\s*\d+\.\d+\.\d+\.\d+\s*$' } | Select-Object -First 1)
}
# The root pipe answers only while macOS's gadget has published the console, and on the 2026-12-08 10:28 leg it answered nothing
# for nine minutes while macOS was demonstrably up (ssh on the USB link answered at once), so the leg failed on one stale address.
# Ask three times, and say what the pipe answered when there is no address in it.
function Try-Addr {
  for ($k = 1; $k -le 3; $k++) {
    $raw = (Usb-Ask)
    $a = (Usb-Addr $raw)
    if ($a) {
      if ($a.Trim() -ne $script:Addr) { $script:Addr = $a.Trim(); L ('address now: ' + $script:Addr) }
      return
    }
    if ($k -eq 3) { L ('the root pipe gave no address: ' + ((($raw | ForEach-Object { "$_" }) | Where-Object { $_ }) -join ' | ')) }
    Start-Sleep 3
  }
}
# Ask where the board is rather than trusting the address this round was started with: the gadget's link-local changes every
# boot, and 192.168.31.98 - the lease the ladder has been taking since Wi-Fi joined - only answers when this host can route
# to it. At 10:28 that address timed out from a host whose WLAN was down, and the leg spent its whole 700 s on it while
# ssh on the gadget's current address answered at once.
function Resolve-Addr { if (-not $script:Addr) { $a = (Usb-Addr (Usb-Ask)); if ($a) { $script:Addr = $a.Trim(); L ('address from the root pipe: ' + $script:Addr) } } }
function MacUp([int]$lim) { $e = (Get-Date).AddSeconds($lim); while ((Get-Date) -lt $e) { Resolve-Addr; if ((Board $script:UpMarkerAsk) -match $script:UpPattern) { return $true }; Try-Addr; Start-Sleep 5 } ; return $false }
# Out-String, not Str: Str joins the lines with spaces, which erases the line starts that the (?m)^ anchor below needs,
# and the wait then never notices HyperOS coming up. Every other round in this tree pipes the listing through Out-String.
function AdbText { ((& $A devices 2>&1) | Out-String) }
function AdbUp([int]$lim) { $e = (Get-Date).AddSeconds($lim); while ((Get-Date) -lt $e) { if ((AdbText) -match "(?m)^$ID\s+device") { return $true }; Start-Sleep 4 } ; return $false }
function Ash($c) { Str (& $A -s $ID shell $c 2>&1) }
function MacMd5([string]$name) { Board ("md5 -q /Users/piano/Piano-marks/" + $name + ".txt 2>&1") }
function AndMd5([string]$name) { (Ash ("md5sum /data/local/tmp/" + $name + ".txt")) -replace ' .*','' }
# The round trip is only worth what the carried file is worth: keep the digest of every marker written here and expect that
# digest back on the way home when the caller did not thread -ExpectMd5 through (an explicit digest still wins).
function Hex32([string]$s) { $m = [regex]::Match($s, '[0-9a-f]{32}'); if ($m.Success) { $m.Value } else { '' } }
function Note-Digest([string]$name, [string]$got) { $h = Hex32 $got; if (-not $h) { return }; if (-not (Test-Path 'logs\markers')) { New-Item -ItemType Directory -Path 'logs\markers' | Out-Null }; Set-Content -Path ('logs\markers\' + $name + '.md5') -Value $h }
function Want-Digest([string]$name) { if ($ExpectMd5) { return $ExpectMd5.Trim() }; $f = 'logs\markers\' + $name + '.md5'; if (Test-Path $f) { return ((Get-Content $f -First 1).Trim()) }; return '' }
function Check-Digest([string]$name, [string]$got, [int]$code, [string]$msg) { $want = Want-Digest $name; if (-not $want) { L ($msg + ': no recorded digest to compare against'); return }; $h = Hex32 $got; if ($h -ne $want) { L ('FAIL: ' + $msg + ' (written ' + $want + ', now ' + $h + ')'); exit $code }; L ($msg + ': digest matches the recorded ' + $want.Substring(0, 8)) }
# The boot guard holds the PMIC restart reason at bootloader from early boot until its health decision at 180 s, and ABL
# boots the installed OS after a reset only when that reason says nothing else: a restart that begins inside the window parks
# the tablet in ABL fastboot and the selector never runs, so a pending one-shot flag is never consumed. Ask the guard first.
function GuardState { Board 'sysctl -n machdep.piano_boot_guard 2>&1 | tr -s "\n" " "' }
# A deferred guard (piano-reset-after, k27 0063) stays off for the whole boot: it holds neither the watchdog decision nor a
# reason of its own to write at restart time, which is exactly the hold this wait is looking for. Waiting for
# "restart reason normal" on such a boot waited the full 300 s and failed the leg on 2026-12-05 17:46.
function GuardClear([int]$lim) { $e = (Get-Date).AddSeconds($lim); while ($true) { $g = GuardState; if ($g -match 'restart reason normal' -or $g -match 'deferred: piano-reset-after') { return $g }; if ((Get-Date) -ge $e) { return '' }; Start-Sleep 5 } }
function InAbl { (((& $F devices 2>&1) | Out-String) -match $ID) }

Resolve-Addr   # which address to use before anything is asked of the board
if ($Direction -eq 'android') {
  if (-not (MacUp 240)) { L 'FAIL: no macOS shell to ask'; exit 1 }
  L ('from macOS boottime: ' + (Board 'sysctl -n kern.boottime'))
  if ($ReadMarker) { $got = MacMd5 $ReadMarker; L ('read back ' + $ReadMarker + ': ' + $got); Check-Digest $ReadMarker $got 2 'macOS marker changed' }
  if ($WriteMarker) { $wrote = Board ('mkdir -p /Users/piano/Piano-marks; printf "PIANO-' + $Tag + '-' + $WriteMarker + ' " > /Users/piano/Piano-marks/' + $WriteMarker + '.txt; date -u +"%Y-%m-%d_%H:%M:%S" >> /Users/piano/Piano-marks/' + $WriteMarker + '.txt; sync; md5 -q /Users/piano/Piano-marks/' + $WriteMarker + '.txt'); Note-Digest $WriteMarker $wrote; L ('marker written: ' + $wrote) }
  L 'staging bootflag.sh on the unit'
  & scp -P 2222 -i $KEY -o StrictHostKeyChecking=no -o UserKnownHostsFile=$env:TEMP\piano-known-hosts -o BatchMode=yes -o LogLevel=ERROR tooling\switch\bootflag.sh ("root@" + $Board + ":/Users/Shared/bootflag.sh") 2>&1 | Out-Null
  L ('flag before: ' + (Board 'PIANO_BOOTFLAG_BACKEND=sysctl sh /Users/Shared/bootflag.sh show 2>&1'))
  L ('request once-android: ' + (Board 'PIANO_BOOTFLAG_BACKEND=sysctl sh /Users/Shared/bootflag.sh once-android 2>&1'))
  L ('flag after: ' + (Board 'PIANO_BOOTFLAG_BACKEND=sysctl sh /Users/Shared/bootflag.sh show 2>&1'))
  L ('flush: ' + (Board 'sync; sysctl -n machdep.piano_data_io 2>&1 | tr -s "\n" " "'))
  L 'waiting for the boot guard to hand back the restart reason before restarting'
  $g = GuardClear $WaitGuard
  if (-not $g) { L ('FAIL: the restart reason is still the guard hold after ' + $WaitGuard + ' s: ' + (GuardState)); exit 5 }
  L ('guard: ' + $g)
  L ('flag still: ' + (Board 'PIANO_BOOTFLAG_BACKEND=sysctl sh /Users/Shared/bootflag.sh show 2>&1'))
  L 'rebooting macOS; the selector on the tablet decides'
  if ($RestartConsole) {
    # cold2 measured the monitor's plain `reset' landing in PSCI about 100 s later with the restart word claimed normal, and
    # normal is the only reason the selector reads a pending one-shot flag from. A launchd shutdown on this set stalls until
    # the 1200 s door bites, and that bite carries reason bootloader: ABL answers it with fastboot and spends the one-shot
    # there, which is what happened at 17:54:54 on 2026-12-05 (the flag said once-Android, the tablet came back in fastboot).
    $t = Join-Path 'logs\usb-console' ('switch-' + $Tag + '-' + $Direction + '-trigger.txt')
    if (Test-Path $t) { Remove-Item $t -Force }
    L ('console reset on ' + $ConsolePort + ', echo in ' + (Split-Path $t -Leaf))
    & (Join-Path $PSScriptRoot 'piano-console.ps1') -Port $ConsolePort -Line 'reset' -WaitSeconds 8 -OutFile $t | Out-Null
  } else {
    . (Join-Path $PSScriptRoot 'restart-door.ps1')
    $asked = Ask-Restart -Tag ('switch-' + $Direction) -Send { param($c) Board $c }
    L ('restart asked of launchd, answer: ' + ($asked -replace '\s+', ' '))
  }
  Start-Sleep -Seconds 75
  if (-not (AdbUp $WaitAndroid)) {
    if (InAbl) { L 'FAIL: the tablet sits in ABL fastboot, so the restart reason still said bootloader when the restart began'; & $F reboot 2>&1 | Out-Null; L 'self-heal: issued fastboot reboot so the tablet is not left stranded' }
    else { L 'FAIL: HyperOS did not come up, the flag did not reach the selector' }
    exit 3
  }
  Start-Sleep 15
  if ($AndReadMarker) { $got = AndMd5 $AndReadMarker; L ('read back ' + $AndReadMarker + ' on HyperOS: ' + $got); Check-Digest $AndReadMarker $got 6 'the HyperOS marker changed' }
  L ('boot_completed=' + (Ash 'getprop sys.boot_completed'))
  L ('prop ro.build.version.incremental = ' + (Ash 'getprop ro.build.version.incremental'))
  L ('prop ro.boot.slot_suffix = ' + (Ash 'getprop ro.boot.slot_suffix'))
} else {
  if (-not (AdbUp 240)) { L 'FAIL: no adb to ask HyperOS'; exit 1 }
  L ('from HyperOS: ' + (Ash 'getprop ro.build.version.incremental'))
  if ($ReadMarker) { $got = AndMd5 $ReadMarker; L ('read back ' + $ReadMarker + ': ' + $got); Check-Digest $ReadMarker $got 2 'HyperOS marker changed' }
  $stamp = Get-Date -Format 'yyyy-MM-dd_HH:mm:ss'
  if ($WriteMarker) { Ash ('printf "PIANO-' + $Tag + '-' + $WriteMarker + ' ' + $stamp + '\n" > /data/local/tmp/' + $WriteMarker + '.txt'); $wrote = AndMd5 $WriteMarker; Note-Digest $WriteMarker $wrote; L ('marker written: ' + $wrote) }
  L 'rebooting HyperOS; the one-shot is spent, the selector defaults to macOS'
  Ash 'reboot' | Out-Null
  if (-not (MacUp $WaitMacos)) { L 'FAIL: macOS did not come back'; exit 4 }
  L ('macOS back at: ' + (Board 'sysctl -n kern.boottime'))
  L ('flag now: ' + (Board 'sysctl -n machdep.piano_bootflag 2>&1'))
  if ($MacReadMarker) { $got = MacMd5 $MacReadMarker; L ('read back ' + $MacReadMarker + ' on macOS: ' + $got); Check-Digest $MacReadMarker $got 7 'the macOS marker changed across the switch' }
}
if ($Direction -eq 'android' -and $WriteMarker) { L ('markers on HyperOS: ' + ((Ash ('ls /data/local/tmp | grep ' + $Tag)) -replace '\s+',' ')) }
L 'done'
