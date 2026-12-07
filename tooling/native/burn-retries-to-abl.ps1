# Spend the A/B retry budget on purpose, so ABL hands us a fastboot door with nobody at the tablet.
#
# Why this is the door: `reset fastboot` is broken on the installed set until k27 0133 is installed (the OID lacks
# CTLFLAG_KERN and the mark does not claim the restart word, docs/results-2026-12-04-the-console-reset-lost-its-reason-twice-over.md),
# an early restart no longer parks since 0078 (measured: a restart inside the guard's 180 s window comes back by itself), and the
# selector's other road to ABL is a held volume-down key. What is left is ABL's own budget: `slot-successful:a` is no on this
# unit, so every native macOS boot spends one `slot-retry-count:a` (measured 7 -> 6 across one boot after --set-active=a, and
# the 12-03 chain spent the whole budget mid-run), and at zero ABL gives up on the slot and waits for a host.
#
#   tooling/native/burn-retries-to-abl.ps1 [-MaxCycles 9] [-WaitBootS 420]
# It only reboots macOS and watches for the fastboot device; it writes nothing itself. Stop conditions: the board answers in
# fastboot (exit 0), the budget is spent but the board is not on the wire (exit 2), or the cycles ran out (exit 3).
param([string]$Board = '192.168.31.98', [int]$MaxCycles = 9, [int]$WaitBootS = 600, [string]$ConsolePort = 'COM5')
. (Join-Path $PSScriptRoot 'board-up.ps1')
$ErrorActionPreference = 'Continue'
Set-Location (Join-Path $PSScriptRoot '..\..')
$KEY = 'retained\backups\usb-dev-key\dev2'
$F = 'out\pt33\platform-tools\fastboot.exe'
$ID = '7ccdd855'
$log = 'logs\burn-retries.log'
function L([string]$m) { $line = (Get-Date -Format 'HH:mm:ss') + ' | ' + $m; Add-Content -Path $log -Value $line; $line }
function Str($b) { ($b | ForEach-Object { "$_" }) -join ' ' }
function Board([string]$c) { (Str (& ssh -n -p 2222 -i $KEY -o StrictHostKeyChecking=no -o UserKnownHostsFile=$env:TEMP\piano-known-hosts -o BatchMode=yes -o LogLevel=ERROR -o ConnectTimeout=12 -o ServerAliveInterval=5 -o ServerAliveCountMax=3 "root@$Board" $c 2>&1)) }
function MacUp([int]$lim) { $e = (Get-Date).AddSeconds($lim); while ((Get-Date) -lt $e) { if ((Board $script:UpMarkerAsk) -match $script:UpPattern) { return $true }; if (InAbl) { return $false }; Start-Sleep 5 }; return $false }
function InAbl { (((& $F devices 2>&1) | Out-String) -match $ID) }
if (-not (Test-Path $F)) { Write-Output 'no fastboot.exe where the rounds expect it (out\pt33\platform-tools)'; exit 4 }
Remove-Item $log -ErrorAction SilentlyContinue
L "=== spending the A/B retry budget on $Board (up to $MaxCycles macOS boots, $WaitBootS s of patience each) ==="
if (InAbl) { L 'already in ABL fastboot, nothing to spend'; exit 0 }
if (-not (MacUp 240)) {
  L 'no shell and no fastboot device: finishing the restart the installed set left parked, through the console monitor'
  L ('monitor: ' + ((& powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $PSScriptRoot 'piano-console.ps1') -Port $ConsolePort -Line 'reset' -WaitSeconds 20 2>&1 | Select-Object -Last 1) -replace '\s+', ' '))
  if (-not (MacUp 360)) { L 'still neither a shell nor a fastboot device; stopping rather than poking a board I cannot read'; exit 2 }
}
L ('starting point: ' + ((Board 'sysctl -n kern.boottime machdep.piano_boot_guard 2>&1 | tr -s "\n" " "') -replace '\s+', ' '))
for ($i = 1; $i -le $MaxCycles; $i++) {
  L ("cycle ${i}: asking macOS for a restart")
  $asked = Get-Date
  $askedForReset = $asked.AddDays(-1)
  Board 'nohup sh -c "sleep 1; reboot" >/dev/null 2>&1 &' | Out-Null
  # A cycle only counts if the shell actually went away: the restart takes a few seconds to tear macOS down, and a wait that
  # starts asking "are you up?" immediately gets a yes from the boot that is still alive. That is how cycles 1 and 4 of the
  # first pass came back in 2 and 3 seconds without spending anything.
  $gone = $false
  $ge = $asked.AddSeconds(120)
  while ((Get-Date) -lt $ge) {
    if (InAbl) { $gone = $true; break }
    if ((Board 'echo gone') -notmatch 'gone') { $gone = $true; break }
    Start-Sleep 2
  }
  if (-not $gone) { L ("cycle ${i}: the shell never went away after 120 s, so no restart began; not counting this cycle") }
  else { L ("cycle ${i}: the shell went away after " + [int] (((Get-Date) - $asked).TotalSeconds) + " s") }
  $e = (Get-Date).AddSeconds($WaitBootS)
  $back = $false
  while ((Get-Date) -lt $e) {
    if (InAbl) { L "cycle ${i}: the board is in ABL fastboot - the budget is spent, and this is the door"; exit 0 }
    if ((Board $script:UpMarkerAsk) -match $script:UpPattern) { $back = $true; break }
    # A restart asked of the installed set (k27 0130, no piano-restart-failover on its line) stops after the processes are
    # killed: the network stack still answers, sshd does not, and only the monitor's reset - PEHaltRestart(kPERestartCPU),
    # 0069's native PSCI SYSTEM_RESET - finishes it (docs/results-2026-12-04-a-restart-asked-for-from-macos-stops-after-the-processes-are-killed-and-the-usb-monitor-finishes-it.md).
    if (((Get-Date) - $asked).TotalSeconds -gt 120 -and ((Get-Date) - $askedForReset).TotalSeconds -gt 90) {
      $askedForReset = Get-Date
      L ("cycle ${i}: no shell after " + [int] ((Get-Date) - $asked).TotalSeconds + " s, asking the console monitor for its reset")
      L ('monitor: ' + ((& powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $PSScriptRoot 'piano-console.ps1') -Port $ConsolePort -Line 'reset' -WaitSeconds 12 2>&1 | Select-Object -Last 1) -replace '\s+', ' '))
    }
    Start-Sleep 5
  }
  if (-not $back) {
    if (InAbl) { L "cycle ${i}: in ABL fastboot after the wait"; exit 0 }
    if (-not $gone) { L "cycle ${i}: still no shell and no fastboot device, and this cycle never began; asking the monitor once more"; L ('monitor: ' + ((& powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $PSScriptRoot 'piano-console.ps1') -Port $ConsolePort -Line 'reset' -WaitSeconds 20 2>&1 | Select-Object -Last 1) -replace '\s+', ' ')); if (MacUp 300) { $back = $true } else { L 'and still nothing'; exit 2 } }
    if ($back) { L ('macOS came back after the extra monitor reset: ' + ((Board 'sysctl -n machdep.piano_boot_guard 2>&1 | tr -s "\n" " "') -replace '\s+', ' ')); continue }
    L "cycle ${i}: no macOS and no fastboot device after ${WaitBootS}s; the board is parked somewhere else - stopping, not rebooting blind"
    exit 2
  }
  L ("cycle ${i}: macOS is back, " + ((Board 'sysctl -n machdep.piano_boot_guard 2>&1 | tr -s "\n" " "') -replace '\s+', ' '))
}
L "spent $MaxCycles cycles and ABL still booted macOS; the budget reading needs a fastboot visit to confirm"
exit 3