# The door that does not need a hand, with the reason each step is what it is.
# The installed kernel loses a restart reason asked for from macOS (measured again tonight at 22:25 and 22:32: `reset fastboot`
# and ABL's own selector both come back as `restart reason normal`, so the board boots the default entry), which closes both
# documented ways into ABL fastboot. But the boot flag is writable from the running system - `sysctl -w machdep.piano_bootflag=1`
# took on 2026-12-04 22:4x, `0 -> 161`, SDAM 0x49 00 -> a1 - so an ordinary restart still lands in HyperOS, and HyperOS can ask
# for its own bootloader. From there the ESP write is the normal -FromAbl round, and the set that goes in is the one whose
# kernel claims the restart word, so the next round needs none of this.
param([string]$Esp = 'ul110-audioguard.img', [string]$Expect = 'd1532bc6838af196d30df33b24912d8b711b4ca03519372614832618fa50a51b', [string]$Tag = 'ul110', [string]$Log = 'logs\ul110-android-door.log', [string]$Board = '')
$ErrorActionPreference = 'Continue'
Set-Location 'E:\project\UniXNU-xiaomipad8pro'
$log = $Log
$F = 'out\pt33\platform-tools\fastboot.exe'; $ADB = 'out\pt33\platform-tools\adb.exe'
$KEY = 'retained\backups\usb-dev-key\dev2'; $UKH = '-oUserKnownHostsFile=' + (Join-Path $env:TEMP 'piano-known-hosts')
if ($Board) { $BOARD = $Board } else {
  $found = ((& python tooling\native\find-tablet.py 2>&1) | Out-String) -split "`n" |
    Where-Object { $_ -match '^\d+\.\d+\.\d+\.\d+$' } | Select-Object -First 1
  $BOARD = ($found -replace '\s+', '')
}
function Board([string]$c) { (((ssh -p 2222 -i $KEY -o StrictHostKeyChecking=no $UKH -o BatchMode=yes -o LogLevel=ERROR -o ConnectTimeout=8 ('root@' + $BOARD) $c 2>&1) | Out-String) -replace "`r", '') }
function L([string]$m) { $line = (Get-Date -Format 'MM-dd HH:mm:ss') + ' | ' + $m; Add-Content -Path $log -Value $line; $line }
L ('board ssh address: ' + $BOARD)
L 'phase A: restart with the flag already read as once-android'
# The flag byte carries the v2 selector magic (0xE0) since the merged encoding, so an armed one-shot-on-Android reads 225
# where a set built before the merge read 161 (v1 magic 0xA0). The ONCE field is bits 1:0 either way, so that is the test.
# A restart on any other byte boots the default entry, which phase B cannot survive: arm it here instead of learning that ten
# minutes later (measured 2026-12-09 12:57, when an unarmed board restarted, came back on macOS under a new link-local
# address, and burned the whole phase-B window).
function Flag { $t = ((Board 'sysctl -n machdep.piano_bootflag') -replace '[^0-9]', ''); $v = 0; if (-not [int]::TryParse($t, [ref]$v)) { $v = -1 }; $v }
function Armed([int]$v) { $v -ge 0 -and ($v -band 3) -eq 1 }
$flag = Flag
L ('flag reads ' + $flag + ' (225 = v2 once-android, 161 = v1 once-android)')
if (-not (Armed $flag)) {
  L 'no pending once-android: writing request 1 (PIANO_REQ_ONCE_ANDROID) before the restart'
  [void](Board 'sysctl -w machdep.piano_bootflag=1')
  $flag = Flag
  L ('flag arms as ' + $flag)
  if (-not (Armed $flag)) { L 'FAIL-A the flag did not arm, so a restart would boot the default entry: nothing restarted'; exit 2 }
}
. (Join-Path $PSScriptRoot 'restart-door.ps1')
$asked = Ask-Restart -Tag ($Tag + '-door') -Send { param($c) Board $c }
L ('restart asked of launchd, answer: ' + (($asked -replace '\s+', ' ')))
L 'phase B: wait for Android on adb'
$d = ''; $end = (Get-Date).AddMinutes(10); $seen = $false
while ((Get-Date) -lt $end) { $d = (& $ADB devices 2>&1 | Out-String); if ($d -match '\sdevice(\s|$)') { $seen = $true; break }; Start-Sleep 5 }
if (-not $seen) {
  L ('FAIL-B no adb: ' + (($d -replace '\s+', ' ')))
  L 'putting the next boot back on macOS so the board is not left in Android'
  $null = Board 'sysctl -w machdep.piano_bootflag=2'
  $null = Ask-Restart -Tag ($Tag + '-back-to-macos') -Send { param($c) Board $c }
  exit 3
}
L ('adb sees ' + (($d -split "`n" | Where-Object { $_ -match '\sdevice' } | Select-Object -First 1) -replace '\s+', ' '))
L ('android says: ' + (((& $ADB shell getprop ro.build.version.incremental 2>&1) | Out-String).Trim()))
L 'phase C: ask Android for its own bootloader'
& $ADB reboot bootloader 2>&1 | ForEach-Object { Add-Content -Path $log -Value ('    ' + $_) }
$ok = $false; $end = (Get-Date).AddMinutes(6)
while ((Get-Date) -lt $end) { if ((& $F devices 2>&1 | Out-String) -match '7ccdd855') { $ok = $true; break }; Start-Sleep 3 }
if (-not $ok) { L 'FAIL-C no fastboot on the wire after Android asked for its bootloader'; exit 4 }
L 'ABL fastboot is on the wire, and no hand was needed: writing the ESP'
& tooling\native\esp-write-round.ps1 -ESP $Esp -Expect $Expect -Tag $Tag -FromAbl 2>&1 | ForEach-Object { Add-Content -Path $log -Value ('    ' + ($_ -replace '\s+', ' ')) }
L ('phase D (esp-write-round -FromAbl) exit=' + $LASTEXITCODE)