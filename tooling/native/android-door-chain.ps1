# The software door into ABL fastboot on the installed set goes through HyperOS. The console verb `reset fastboot` loses its
# reason on the kernel that is running (documented in docs/results-2026-12-04-the-console-reset-lost-its-reason-twice-over.md
# and measured again tonight at 22:25, when it cost a plain reboot), so the ESP cannot be written from macOS. Android's own
# reboot-to-bootloader needs no hand at all, and the boot flag is how macOS hands the next boot over (tooling/switch/bootflag.sh).
# After this round the installed kernel is the one that claims the restart word, so the console door should work by itself.
$ErrorActionPreference = 'Continue'
Set-Location 'E:\project\UniXNU-xiaomipad8pro'
$log = 'logs\ul110-android-door.log'
$F = 'out\pt33\platform-tools\fastboot.exe'; $ADB = 'out\pt33\platform-tools\adb.exe'
function L([string]$m) { $line = (Get-Date -Format 'MM-dd HH:mm:ss') + ' | ' + $m; Add-Content -Path $log -Value $line; $line }
L 'phase A: hand the next boot to Android once'
& tooling\native\switch-round.ps1 -To android 2>&1 | ForEach-Object { Add-Content -Path $log -Value ('    ' + ($_ -replace '\s+', ' ')) }
L 'phase B: wait for adb'
$d = ''; $end = (Get-Date).AddMinutes(9)
while ((Get-Date) -lt $end) { $d = (& $ADB devices 2>&1 | Out-String); if ($d -match 'device$') { break }; Start-Sleep 5 }
if ($d -notmatch 'device$') { L ('FAIL-B no adb: ' + ($d -replace '\s+', ' ')); exit 3 }
L ('adb sees: ' + (($d -split "`n" | Where-Object { $_ -match 'device' } | Select-Object -First 1) -replace '\s+', ' '))
L 'phase C: ask Android for its bootloader'
& $ADB reboot bootloader 2>&1 | ForEach-Object { Add-Content -Path $log -Value ('    ' + $_) }
$ok = $false; $end = (Get-Date).AddMinutes(5)
while ((Get-Date) -lt $end) { if ((& $F devices 2>&1 | Out-String) -match '7ccdd855') { $ok = $true; break }; Start-Sleep 3 }
if (-not $ok) { L 'FAIL-C no fastboot on the wire after the Android door'; exit 4 }
L 'in ABL fastboot, without a hand: writing the ESP'
& tooling\native\esp-write-round.ps1 -ESP 'ul110-audioguard.img' -Expect 'd1532bc6838af196d30df33b24912d8b711b4ca03519372614832618fa50a51b' -Tag 'ul110' -FromAbl 2>&1 | ForEach-Object { Add-Content -Path $log -Value ('    ' + ($_ -replace '\s+', ' ')) }
L ('phase D (esp-write-round -FromAbl) exit=' + $LASTEXITCODE)