# One unattended acceptance run on the installed set: cold boots, then macOS <-> HyperOS rounds.
# Every leg runs in its own powershell.exe so $LASTEXITCODE means something: calling a .ps1 with & leaves the
# previous external command's code in place, which is how four switch legs were once logged as exit=0 in one second.
# Nothing here writes outside boot_a and the markers on the Data store.
#   tooling/native/acceptance-rounds.ps1 -Prefix ul25 -Note "ul25-quiet 372a4f5b (flip 2, l8status 600000, adc 30)"
param([Parameter(Mandatory=$true)][string]$Prefix,
      [string]$Note = "",
      [int]$ColdBoots = 3,
      [int]$SwitchRounds = 2,
      # The restart trigger has to be one that actually resets this set. Two launchd-owned asks parked instead: the console
      # shows reboot(2) with opts 0 returning 0 - a sync, not a restart - and no shutdown line at all (ul180acc2-cold1,
      # ul180acc3-cold1), and this set boots with piano-restart-failover off, so a parked board waits for a power button.
      # The console shell resets on its own and is the only trigger proven here (ul180acc3-cold2/cold3 both booted), so it
      # is the default; -ColdModes grades the software triggers one leg at a time without touching the other legs.
      [ValidateSet('shutdown','detached','shell','console','abl','door')][string]$ColdMode = 'console',
      [string[]]$ColdModes = @(),
      [string]$LogName = "",
      [string]$Board = "",
      [int]$SshPort = 2222)
$ErrorActionPreference = "Continue"
$D = Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
$PS = "C:\WINDOWS\System32\WindowsPowerShell\v1.0\powershell.exe"
if ($LogName) { $log = Join-Path $D $LogName } else { $log = Join-Path $D ("logs\" + $Prefix + "-rounds.log") }
function L([string]$m) { Add-Content -Path $log -Encoding ascii -Value ((Get-Date -Format 'HH:mm:ss') + ' | ' + $m) }
# Every line reaches the log as it arrives: a cold-boot leg runs ten minutes, and collecting the leg's whole output before writing
# any of it left the log empty for all of them, which reads exactly like a hung tablet.
function OneLeg([string]$file, [string[]]$argv_) {
# The board address and the SSH port go only to the legs that declare them (see the cold leg below): switch-round.ps1
# speaks fastboot and adb and has neither parameter, so appending -SshPort to it killed all four switch legs in one second (ul30b, 23:41).
  & $PS -NoProfile -ExecutionPolicy Bypass -File $file @argv_ 2>&1 |
    ForEach-Object { Add-Content -Path $log -Encoding ascii -Value ("    " + (($_ -replace '\s+', ' '))) }
  return $LASTEXITCODE
}
L ("=== acceptance on " + $Prefix + " :: " + $Note)
$fail = 0
for ($n = 1; $n -le $ColdBoots; $n++) {
  $mode = if ($ColdModes.Count -ge $n) { $ColdModes[$n - 1] } else { $ColdMode }
  L "cold$n ($mode) start"
  $argv_ = @("-Marker", "$Prefix-cold$n", "-Name", "$Prefix-cold$n", "-Mode", $mode)
  if ($Board)   { $argv_ += @("-Board", $Board) }
  if ($SshPort) { $argv_ += @("-SshPort", "$SshPort") }
  $rc = OneLeg (Join-Path $D "tooling\native\cold-boot-round.ps1") $argv_
  L ("cold$n exit=" + $rc)
  if ($rc) { $fail++ }
}
for ($r = 1; $r -le $SwitchRounds; $r++) {
  L "sw$r -> android start"
  $rc = OneLeg (Join-Path $D "tooling\native\switch-round.ps1") @("-To", "android", "-WriteMarker", "$Prefix-sw$r-android", "-Note", $Note)
  L ("sw$r-android exit=" + $rc)
  if ($rc) { $fail++ }
  L "sw$r -> macos start"
  $rc = OneLeg (Join-Path $D "tooling\native\switch-round.ps1") @("-To", "macos", "-WriteMarker", "$Prefix-sw$r-macos", "-Note", $Note)
  L ("sw$r-macos exit=" + $rc)
  if ($rc) { $fail++ }
}
L ("rounds done, failures=" + $fail)
exit $fail
