# Put boot_a's slot-successful bit back after a round that rewrote boot_a, and prove it, without a hand on the tablet.
#
# Why this exists: the switch leg packs a new selector into boot_a, and a rewritten boot_a arrives with the A/B bookkeeping that
# fastboot writes for a fresh image - slot-successful:a no, slot-retry-count:a 5. ABL then spends one retry on every macOS boot,
# and when the budget reaches zero it refuses the slot and waits in fastboot for a host (docs/persistent-boot.md §7). So a suite
# that ends "failures=0" can still hand the next round a board that is one cold boot from stopping on its own.
#
#   tooling/native/slot-rearm.ps1                      # read, re-arm when it is not successful, reboot back to macOS
#   tooling/native/slot-rearm.ps1 -Force               # re-arm even when the flags already look right
#   tooling/native/slot-rearm.ps1 -CheckOnly           # read and leave the board in macOS, write nothing
#
# Only boot_a's GPT attribute bit and its CRC move (tooling/persist/maint-session.py's slot-success-crc step, which backs up both
# copies of LUN 4's GPT first). userdata, super and the Android partitions are not part of this.
param([string]$Id = '7ccdd855', [string]$Port = 'COM5', [string]$Board = '192.168.31.98', [int]$SshPort = 2222,
      [string]$Key = 'retained\backups\usb-dev-key\dev2', [string]$Fastboot = 'out\pt33\platform-tools\fastboot.exe',
      [int]$BootSeconds = 420, [string]$Log = '', [switch]$Force, [switch]$CheckOnly)
. (Join-Path $PSScriptRoot 'board-up.ps1')
$ErrorActionPreference = 'Continue'
$D = Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
Set-Location $D
if (-not $Log) { $Log = 'logs\usb-console\slot-rearm-' + (Get-Date -Format 'MMdd-HHmmss') + '.log' }
if (-not (Test-Path (Split-Path -Parent $Log))) { New-Item -ItemType Directory -Path (Split-Path -Parent $Log) | Out-Null }
function Log($m) { $line = ('{0:HH:mm:ss} {1}' -f (Get-Date), $m); Add-Content -Path $Log -Value $line; Write-Host $line }
function Str($blocks) { ($blocks | ForEach-Object { "$_" }) -join ' ' }
function Board($cmd) {
  Str (& ssh -n -p $SshPort -i $Key -o StrictHostKeyChecking=no -o UserKnownHostsFile=$env:TEMP\piano-known-hosts -o BatchMode=yes -o LogLevel=ERROR `
        -o ConnectTimeout=10 -o ServerAliveInterval=5 -o ServerAliveCountMax=3 "root@$Board" $cmd 2>&1)
}
function Wait-Board([int]$Limit) {
  $end = (Get-Date).AddSeconds($Limit)
  while ((Get-Date) -lt $end) {
    $live = Get-LiveBoard $Board $SshPort; if ($live -ne $Board) { Log ("board: now at " + $live); $Board = $live }
    if ((Board $script:UpMarkerAsk) -match $script:UpPattern) { return (Board 'sysctl -n kern.boottime; uptime') }   # uptime is a program here, not a sysctl oid
    Start-Sleep -Seconds 10
  }
  return ''
}
function Get-Slot {
  $flags = @{}
  foreach ($k in 'slot-successful:a', 'slot-unbootable:a', 'slot-retry-count:a') {
    $r = Str (& $Fastboot -s $Id getvar $k 2>&1)
    # fastboot prints the answer and then its own "Finished. Total time:" on the next line, and the reads here are joined with
    # spaces: take the first token after the name, which is the value.
    if ($r -match "$k`: *([A-Za-z0-9]+)") { $flags[$k] = $Matches[1] } else { $flags[$k] = 'unreadable' }
    Log ("  {0} = {1}" -f $k, $flags[$k])
  }
  return $flags
}
function Wait-Abl {
  # Look before speaking: the door usually put the board here already, and asking a dead console for a reset in that
  # case costs half a minute of grace before it fails anyway (13:56: the ask ran while the board was in fastboot, the
  # port did not exist, and the sender threw).
  if ((Str (& $Fastboot devices 2>&1)) -match $Id) { return $true }
  & "$PSScriptRoot\piano-console.ps1" -Port $Port -Line 'reset fastboot' -WaitSeconds 5 -NoReply | Out-Null
  $end = (Get-Date).AddSeconds(180)
  while ((Get-Date) -lt $end) {
    if ((Str (& $Fastboot devices 2>&1)) -match $Id) { return $true }
    Start-Sleep -Seconds 3
  }
  return $false
}
Log ("slot re-arm start: id $Id, port $Port, check-only=$CheckOnly force=$Force")
if (-not (Wait-Abl)) { Log 'FAIL: no fastboot device after the console reset'; exit 1 }
Log 'ABL A/B:'
$pre = Get-Slot

# An exhausted retry budget is what puts a slot where ABL refuses to boot it (slot-unbootable:a yes with retry 0), and
# maint-session's preflight stops on exactly that flag, so this tool could not repair the state the parks leave behind
# (13:58 today: maint-session exit=3 with the board still in fastboot). --set-active=a is the ABL verb that refills the
# retries and clears unbootable, and it writes A/B metadata only (tooling/persist/maint-session.py's own note on it).
# The budget, not only the unbootable bit, is what makes ABL refuse. maint-session's own preflight stops at retry 0
# and names --set-active=a as the refill (18:45 today: unbootable no, retry 0, successful no, and every write round
# died at that door), and one retry left is the same stall one boot later - so refill at 0 or 1 as well.
if ($pre['slot-unbootable:a'] -eq 'yes' -or $pre['slot-retry-count:a'] -match '^[01]$') {
  Log 'slot a is refused by ABL (unbootable, or the retry budget is spent or nearly): refilling it with --set-active=a first'
  Str (& $Fastboot -s $Id --set-active=a 2>&1) | Out-Null
  $pre = Get-Slot
}
$needs = ($pre['slot-successful:a'] -ne 'yes') -or ($pre['slot-retry-count:a'] -match '^[0-3]$')
# An unreadable flag is not a reason to write the GPT. The same read comes back empty after a flaky USB reset, and the write
# below edits both GPT copies, so an unreadable state reboots back to macOS and leaves the call to a person; -Force overrides.
if ((-not $Force) -and (@($pre.Values) -contains 'unreadable')) {
  Log 'FAIL: the A/B flags did not read cleanly; refusing to write the GPT on an unreadable state'
  Str (& $Fastboot -s $Id reboot 2>&1) | Out-Null
  $up = Wait-Board $BootSeconds
  if (-not $up) { Log 'FAIL: the board did not come back to macOS'; exit 1 }
  Log ("macOS again: " + $up + "; re-arm needs a person"); exit 3
}
if ($CheckOnly) {
  Log ('check-only: ' + $(if ($needs) { 'the bit does need re-arming' } else { 'the flags are fine' }) + '; rebooting back to macOS')
  Str (& $Fastboot -s $Id reboot 2>&1) | Out-Null
  $up = Wait-Board $BootSeconds
  if (-not $up) { Log 'FAIL: the board did not come back to macOS'; exit 1 }
  Log "macOS again: $up"; exit $(if ($needs) { 2 } else { 0 })
}
if (-not $needs -and -not $Force) {
  Log 'the flags are already right; nothing to write'
  Str (& $Fastboot -s $Id reboot 2>&1) | Out-Null
  $up = Wait-Board $BootSeconds
  if (-not $up) { Log 'FAIL: the board did not come back to macOS'; exit 1 }
  Log "macOS again: $up"; exit 0
}
# The maintenance session wants its own absolute paths; only fill in what the caller did not set.
if (-not $env:PIANO_V110)          { $env:PIANO_V110 = Join-Path $D 'out\inputs\v110' }
if (-not $env:PIANO_UNIT_PROFILE)  { $env:PIANO_UNIT_PROFILE = Join-Path $D 'out\unit-profile\piano-7ccdd855-shim.json' }
if (-not $env:PIANO_BACKUP_DIR)    { $env:PIANO_BACKUP_DIR = Join-Path $D 'retained\backups' }
if (-not $env:PIANO_PERSIST_OUT)   { $env:PIANO_PERSIST_OUT = Join-Path $D 'out\persistent' }
# The maintenance image answers on this unit's own USB-link address, and prepared.json beside the prepared image says which one
# its rewritten initramfs baked in. The reference machine's 192.168.88.2 is only a last resort: on this machine the baked address is
# 10.80.216.86, and the hardcoded default is why maint-session sat 420 s on a live shell and stopped at exit=3 (2026-12-11 02:08).
if (-not $env:PIANO_MAINT_HOST) {
  $mj = Join-Path $D 'out\persistent\maint\prepared.json'
  if (Test-Path $mj) { $env:PIANO_MAINT_HOST = (Get-Content $mj -Raw | ConvertFrom-Json).identity.device_ip }
}
if (-not $env:PIANO_MAINT_HOST)    { $env:PIANO_MAINT_HOST = '192.168.88.2' }
Log ('maint host ' + $env:PIANO_MAINT_HOST)
if (-not $env:PIANO_SERIAL)        { $env:PIANO_SERIAL = $Id }
Log 'writing bit 54 of boot_a in both GPT copies (slot-success-crc)'
python tooling\persist\maint-session.py maint-boot map backup slot-success-crc check maint-exit --new-backup *>> $Log
$rc = $LASTEXITCODE
Log ("maint-session exit=$rc")
Str (& $Fastboot -s $Id reboot 2>&1) | Out-Null
$up = Wait-Board $BootSeconds
if (-not $up) { Log 'FAIL: the board did not come back to macOS'; exit 1 }
Log "macOS again: $up"
if ($rc) { Log 'FAIL: the write step did not report success'; exit 1 }
Log 'done: re-armed and back in macOS'
exit 0
