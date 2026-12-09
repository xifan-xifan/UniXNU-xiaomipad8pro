# Resume an unattended acceptance pass from whatever the tablet is doing, so one hand on the power key is the only human step:
# find the board, get it into macOS, write the installed set, then run the legs the acceptance list is made of and build the record.
#   tooling/native/resume-and-accept.ps1 -Tag ul97failover -ESP ul97-failover.img -Expect 8a398af6... -Legs all
# Nothing here presses a button and nothing asks: the board is reached over USB (fastboot) or over the SSH the daily set listens on.
# A step that fails stops the chain, because a leg run after a failure would grade something other than what it claims to grade.
param([Parameter(Mandatory=$true)][string]$Tag,[string]$ESP = '',[string]$Expect = '',
      [string]$Serial = '7ccdd855',[string]$Key = 'retained\backups\usb-dev-key\dev2',[int]$SshPort = 2222,
      [int]$WaitMinutes = 360,[ValidateSet('all','colds','switches','hard','none')][string]$Legs = 'all',
      [string]$MonitorPort = 'COM5',[switch]$SkipFlash,[switch]$SkipReArm,[string]$RestartTag = '',[switch]$QuietColds,[string]$ColdModes = 'shutdown,console,abl')
. (Join-Path $PSScriptRoot 'board-up.ps1')
$ErrorActionPreference = 'Continue'
$D = Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
Set-Location $D
$FB = 'out\pt33\platform-tools\fastboot.exe'
$ADB = 'out\pt33\platform-tools\adb.exe'
$PS = 'C:\WINDOWS\System32\WindowsPowerShell\v1.0\powershell.exe'
$LOG = 'logs\' + $Tag + '-resume.log'
$UKH = '-oUserKnownHostsFile=' + (Join-Path $env:TEMP 'piano-known-hosts')
. (Join-Path $PSScriptRoot 'monitor-door.ps1')   # the parked restart's other door, judged by the kernel's own reply
function L([string]$m) { $line = (Get-Date -Format 'HH:mm:ss') + ' | ' + $m; Add-Content -Path $LOG -Encoding ascii -Value $line; Write-Host $line }
$CHLOG = 'logs\' + $Tag + '-channel.log'
# A leg whose board stopped answering does not fail: it prints nothing, and thirteen "nothing" rows read as thirteen hardware
# verdicts (2026-12-04). Record, next to every step, whether the board answered and the raw ssh words when it did not, so the
# summary can name the blind window instead of grading it.
function Channel-Probe([string]$before) {
  $what = ($before -replace '.*\\', '' -replace '\.ps1$', '')
  $addr = Board-Address
  if (-not $addr) { $line = 'DOWN | no address from find-tablet.py'; Add-Content -Path $CHLOG -Value ((Get-Date -Format 'MM-dd HH:mm:ss') + ' | ' + $what + ' | ' + $line); return }
  $S = @('-n', '-p', "$SshPort", '-i', $Key, '-o', 'StrictHostKeyChecking=no', $UKH, '-o', 'BatchMode=yes', '-o', 'LogLevel=ERROR', '-o', 'ConnectTimeout=20')
  $out = (((ssh @S ('root@' + $addr) 'echo CHANNEL_UP' 2>&1) | Out-String) -replace '\s+', ' ').Trim()
  $line = if ($out -match 'CHANNEL_UP') { 'UP | ' + $addr } else { 'DOWN | ' + $addr + ' | ' + $out }
  Add-Content -Path $CHLOG -Value ((Get-Date -Format 'MM-dd HH:mm:ss') + ' | ' + $what + ' | ' + $line)
}
function One([string]$file, [string[]]$argv_) {
  Channel-Probe $file
  & $PS -NoProfile -ExecutionPolicy Bypass -File $file @argv_ 2>&1 |
    ForEach-Object { Add-Content -Path $LOG -Encoding ascii -Value ('    ' + (($_ -replace '\s+', ' '))) }
  return $LASTEXITCODE
}
function Board-Address {
  $seen = ((& D:\python3\python.exe 'tooling\native\find-tablet.py' 2>$null) | Out-String).Trim()
  if (-not $seen) { return '' }
  return (($seen -split "`r?`n")[0]).Trim()
}
# The three ways the board can answer, in the order that costs least: fastboot over USB, the daily set's SSH, then HyperOS' adb.
function State {
  if (((& $FB devices 2>&1) | Out-String) -match [regex]::Escape($Serial)) { return 'fastboot' }
  $addr = Board-Address
  if ($addr) { $script:LastAddr = $addr }
  if ($addr) {
    $SSH = @('-n', '-p', "$SshPort", '-i', $Key, '-o', 'StrictHostKeyChecking=no', $UKH, '-o', 'BatchMode=yes', '-o', 'LogLevel=ERROR', '-o', 'ConnectTimeout=20')
    if ((((ssh @SSH ('root@' + $addr) $script:UpMarkerAsk 2>&1) | Out-String) -match $script:UpPattern)) { return 'macos' }
  }
  if (((& $ADB devices 2>&1) | Out-String) -match [regex]::Escape($Serial)) { return 'android' }
  return 'off'
}
function Wait-Any {
  $t0 = Get-Date
  $end = $t0.AddMinutes($WaitMinutes)
  while ((Get-Date) -lt $end) {
    $s = State
    if ($s -ne 'off') { L ("the board answers as $s after " + [int]((Get-Date) - $t0).TotalSeconds + 's'); return $s }
    Start-Sleep -Seconds 20
  }
  return 'off'
}
L ('=== resume: tag ' + $Tag + ', ESP ' + $(if ($ESP) { $ESP } else { '(no flash)' }) + ', legs ' + $Legs)
$s = Wait-Any
if ($s -eq 'off') {
  # Nothing on fastboot, ssh or adb is not the same as the kernel being gone: on 2026-12-04 the counter threads kept
  # printing on the monitor port for hours in exactly this state, while the monitor's command path stopped answering at all.
  # When that path does answer, `reset fastboot` is a door that needs no hand, so it gets one try - and one try only -
  # before this says a hand is needed (tooling/native/monitor-door.ps1).
  $door = Try-MonitorFastboot -Port $MonitorPort
  L ('monitor door: ' + $door.Line)
  if ($door.Verdict -eq 'landed') {
    $t0 = Get-Date
    while (((Get-Date) - $t0).TotalSeconds -lt 150) { $s = State; if ($s -eq 'fastboot') { break }; Start-Sleep -Seconds 5 }
    if ($s -eq 'fastboot') { L 'the monitor door opened into ABL fastboot, which touches no partition'; & $FB -s $Serial reboot 2>&1 | Out-Null; Start-Sleep -Seconds 25; $s = Wait-Any }
  }
}
if ($s -eq 'off') { L 'nothing answered inside the wait and the monitor took no restart: only a hand on the power key opens the door'; exit 5 }
if ($s -eq 'fastboot') { L 'in ABL fastboot: rebooting it, which touches no partition'; & $FB -s $Serial reboot 2>&1 | Out-Null; Start-Sleep -Seconds 25; $s = Wait-Any }
if ($s -eq 'android') { L 'HyperOS is up: asking it for the bootloader, whose default entry is the installed set'; & $ADB -s $Serial reboot bootloader 2>&1 | Out-Null; Start-Sleep -Seconds 30; & $FB -s $Serial reboot 2>&1 | Out-Null; Start-Sleep -Seconds 25; $s = Wait-Any }
if ($s -ne 'macos') { L "the board came up as $s and the chain needs macOS: stopping here rather than grading the wrong thing"; exit 6 }
$addr = Board-Address
foreach ($try in 1..4) { if ($addr) { break }; Start-Sleep 5; $addr = Board-Address }  # the ports re-enumerate right after the resident handover; one miss is not a dead pipe
if (-not $addr -and $script:LastAddr) { $addr = $script:LastAddr; L ('address from the opening probe: ' + $addr) }
# The console is the only witness for three things this pass is graded on: the four hops inside a slow fullscreen animation,
# the line a latched audio mute prints (sleep-contract1: owner fail-safe mute) and PianoTouch's own orientation line. A
# per-round capture cannot see a spontaneous reboot, so one resident capture covers the whole pass; it hands the ports to any
# round that touches logs\usb-console\.busy, so it never fights a leg (tooling/native/capture-com.ps1 -Resident).
foreach ($old in @(& Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" -EA SilentlyContinue | Where-Object { $_.CommandLine -match 'capture-com\.ps1' -and $_.CommandLine -match '-Resident' })) { Stop-Process -Id $old.ProcessId -Force -EA SilentlyContinue }
$null = Start-Process $PS -ArgumentList @('-NoProfile','-ExecutionPolicy','Bypass','-File','tooling\native\capture-com.ps1','-Resident','-ExcludePorts','COM6,COM7') -WindowStyle Hidden
Start-Sleep -Seconds 6
$comPid = @(& Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" -EA SilentlyContinue | Where-Object { $_.CommandLine -match 'capture-com\.ps1' -and $_.CommandLine -match '-Resident' } | ForEach-Object { $_.ProcessId })
L ('resident console capture ' + $(if ($comPid) { 'PID ' + ($comPid -join ',') } else { 'did not start' }) + ' (segments in logs\usb-console\resident\)')
L ('macOS at ' + $addr)
# The listener every leg talks to used to be kept alive only for an unsuccessful exit, and sshd -D leaves 0 when it is
# signalled, so one stray signal silenced the whole pass: the ul102 summary lists 13 legs missing with nothing to say why
# (docs/results-2026-12-04-...-our-own-mute-latch-never-lets-go.md read it as audio, and the legs were already blind by then).
$rc = One 'tooling\native\refresh-sshd-job.ps1' @('-Board', $addr, '-SshPort', "$SshPort", '-Key', $Key)
L ('supervised ssh listener exit=' + $rc)
if ($rc -ne 0) { L 'the command channel is not sound: stopping before the legs can produce a table full of misleading missings'; exit 11 }
if (-not $SkipFlash) {
  if (-not $ESP -or -not $Expect) { L 'a flash needs -ESP and -Expect: refusing to guess which set to write'; exit 7 }
  $rc = One 'tooling\native\esp-write-round.ps1' @('-ESP', $ESP, '-Expect', $Expect, '-Tag', $Tag, '-Board', $addr)
  L ('esp-write-round exit=' + $rc)
  if ($rc -ne 0) { L 'the write round did not prove itself, stopping before any grading'; exit 8 }
  $addr = Board-Address
}
# A macOS boot spends one A/B retry and only Android marks the slot successful, so the budget is armed before the legs start
# spending it: six were left on 2026-12-04 and the restart round plus three cold boots need more than that
# (docs/results-2026-12-03-the-a-b-retry-budget-ran-out-mid-chain-and-only-a-host-refresh-opens-the-door.md).
if (-not $SkipReArm) {
  if (-not $addr) { $addr = Board-Address }
  $rc = One 'tooling\native\slot-rearm.ps1' @('-Board', $addr, '-SshPort', "$SshPort", '-Key', $Key)
  L ('slot re-arm before the legs exit=' + $rc)
  if ($rc -eq 1) { L 'the re-arm leg could not bring the board back to macOS: stopping before the legs grade the wrong thing'; exit 9 }
  if ($rc -ne 0) { L ('the re-arm leg left the A/B flags unreadable (exit ' + $rc + '); the legs go ahead, because a mid-chain park is caught in ABL by a host and the suite re-arms at the end') }
  $addr = Board-Address
}
if (-not $RestartTag) { $RestartTag = 'nr' + (($Tag -replace '[^0-9]', '') + 'x') }
$rc = One 'tooling\native\normal-restart-round.ps1' @('-Tag', $RestartTag, '-Tries', '4', '-Board', $addr, '-SshPort', "$SshPort", '-Witness')
L ('normal-restart-round exit=' + $rc + ' (0 clean, 2 parked, 3 back only at the deadline, 1 hung or lost)')
if ($Legs -ne 'none') {
  $coldargv = @('-Prefix', $Tag, '-Note', ($Tag + ' resumed'), '-Board', $addr, '-SshPort', "$SshPort", '-Legs', $Legs)
  if ($QuietColds) { $coldargv += '-QuietColds' }
  if ($ColdModes) { $coldargv += @('-ColdModes', $ColdModes) }
  $rc = One 'tooling\native\overnight-suite.ps1' $coldargv
  L ('overnight-suite exit=' + $rc)
if ($Legs -ne 'none') {
  # Three times now the owner has found the glass decoded upside down, and the finger leg cannot run with nobody at the panel, so
  # ask the driver itself what it thinks this unit is (tooling/native/touch-flip-check.ps1). The summary gives it its own row.
  $rc = One 'tooling\native\touch-flip-check.ps1' @('-Board', $addr, '-SshPort', "$SshPort", '-Key', $Key, '-Tag', $Tag)
  L ('touch flip check exit=' + $rc + ' (0 as this unit is mounted, 3 decoded otherwise; logs\' + $Tag + '-flipcheck.log)')
}
}
foreach ($p in @(& Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" -EA SilentlyContinue | Where-Object { $_.CommandLine -match 'capture-com\.ps1' -and $_.CommandLine -match '-Resident' })) { Stop-Process -Id $p.ProcessId -Force -EA SilentlyContinue }
L 'resident console capture stopped: the ports are free for the next round'
$rc = One 'tooling\native\acceptance-summary.ps1' @('-Prefix', $Tag)
L ('acceptance-summary exit=' + $rc + ' -> logs\' + $Tag + '-acceptance.md')
exit 0
