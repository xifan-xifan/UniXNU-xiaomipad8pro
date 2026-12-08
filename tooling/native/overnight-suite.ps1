# One unattended acceptance pass on the installed set, with the three reset paths deliberately different:
#   cold1 = `shutdown -r +1` (what a user does), cold2 = the console's `reset`, cold3 = through ABL fastboot;
#   then two macOS <-> HyperOS round trips, each writing and reading a marker, then one PMIC-level hard reset
#   with a writer still busy on the Data volume (the case that loses data if the store is not resumable).
# Nothing presses a button, nothing asks. Only boot_a and the markers on the Data store are touched.
#   tooling/native/overnight-suite.ps1 -Prefix ul34 -Note "ul34-wb 38c38b91 (120 Hz, clean-skip, touch 19200, write-back)"
param([string]$ConsoleLog = '',[Parameter(Mandatory=$true)][string]$Prefix,[string]$Note = "",[string]$Board = "",[int]$SshPort = 2222,
      [ValidateSet('yes','no')][string]$HardReset = 'yes',
      [ValidateSet('all','colds','switches','hard')][string]$Legs = 'all', [switch]$NoReArm, [switch]$QuietColds, # The three triggers, in order. On a set whose boot guard defers the restart (piano-reset-after), only two triggers can
# actually carry it: launchd detached (the ssh-issued /sbin/shutdown -r +1 stalls at WAITING_ON_COALITIONS and a stalled
# teardown parks the board with the kernel alive, port 2222 closed and fastboot empty - ul127acc-cold1 on 2026-12-05 19:43),
# and the guard's own bite. The console `reset` and `reset fastboot` legs cannot be used at all on such a set, because k27
# 0081's mark clears the SDAM reason and claims it as normal before its own byte lands.
[string]$ColdModes = 'detached,door,door', [int]$DoorWait = 1500, [string]$ConsolePort = 'COM6',   # 'shell' asks through the kernel's user pipe, which is COM6 on this host: COM5 is the ABL console, and while macOS runs nothing there takes a command (ul182acc-cold2 18:41:44 read NOT-STARTED, and piano-console.ps1 -Port COM6 answered an echo in 3 s)
      [string]$ImageLeaf = '')   # the staged ESP leaf (out\persistent\NAME.img): park-exit proves the console-reset door from its bytes
$ErrorActionPreference = 'Continue'
$D = Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
Set-Location $D
$PS = "C:\WINDOWS\System32\WindowsPowerShell\v1.0\powershell.exe"
$log = Join-Path $D ("logs\" + $Prefix + "-suite.log")
function L([string]$m) { Add-Content -Path $log -Encoding ascii -Value ((Get-Date -Format 'HH:mm:ss') + ' | ' + $m) }
function OneLeg([string]$file, [string[]]$argv_) {
  & $PS -NoProfile -ExecutionPolicy Bypass -File $file @argv_ 2>&1 |
    ForEach-Object { Add-Content -Path $log -Encoding ascii -Value ("    " + (($_ -replace '\s+', ' '))) }
  return $LASTEXITCODE

# A parked board answers to nothing the suite can send, so the later legs only mean something if the board came back.
# park-exit.ps1 names the state from the four doors and asks the console for a reset only on a set whose staged image proves the
# driver ends that reset with its own watchdog (package/PianoDwc3/ResetDoor.h); without that proof it stops, as this suite always did.
function Try-ParkExit([string]$why) {
  if (-not $ImageLeaf) { L ($why + ', and -ImageLeaf was not given, so the door cannot be proven from bytes: stopping'); return 1 }
  $argv_ = @('-Send', '-ImageLeaf', $ImageLeaf)
  if ($Board) { $argv_ += @('-Board', $Board) }
  if ((OneLeg (Join-Path $D 'tooling\native\park-exit.ps1') $argv_) -eq 0) {
    L ($why + ': the console reset, which the driver ends with its own watchdog, brought the board back, so the suite goes on'); return 0
  }
  L ($why + ': park-exit did not bring the board back (logs\park-exit.log has the state) - stopping'); return 1
}
}
function Test-Shell([string]$a) {
  # A link-local address dies with the boot that made it, and on this host a connect to one that is gone costs the
  # 21 s default, which is how a 900 s wait became 36 minutes of silence (ul182acc, 2026-12-08: the board was back in
  # macOS on a new address from 17:23 and the suite's hard leg kept ringing the number it was handed at 16:55).
  $c = New-Object Net.Sockets.TcpClient
  try { if ($c.ConnectAsync($a, $SshPort).Wait(3000)) { $c.Close(); return $true } } catch { }
  try { $c.Close() } catch { }
  return $false
}
function Wait-Shell([int]$Limit) {
  # The legs before a reset end on a boot transition, and hard-reset-round refuses without a shell
  # (FAIL-0 no macOS shell before the reset, 2026-12-05 22:02:48 on ul127acc after dv1-macos handed
  # the board back still booting). Hand it a board that answers instead of burning the leg.
  if (-not $Board) { return $true }   # no address given: let the leg do its own subnet hunt
  $t = 0
  while ($t -lt $Limit) {
    if (Test-Shell $Board) { return $true }
    # Every boot picks a new link-local address, so a recorded one is a hint: after a minute of silence follow the
    # resolver the chains use and keep its answer, because the legs after this one are handed $Board as an argument.
    if ($t -ge 45) {
      $live = ((& $PS -NoProfile -ExecutionPolicy Bypass -File (Join-Path $D 'tooling\native\board-address.ps1') 2>$null) | Out-String).Trim() -split ' ' | Select-Object -First 1
      if ($live -and $live -ne $Board -and (Test-Shell $live)) {
        L ("board: following it to " + $live + " (the recorded " + $Board + " answers to nothing)")
        $script:Board = $live; return $true
      }
    }
    Start-Sleep -Seconds 15; $t += 15
  }
  return $false
}


$fail = 0
# -Note reaches switch-round.ps1 inside an argument array, where an empty string is dropped before binding and the leg
# then dies on MissingArgument without touching the tablet. The set name is the note a reader wants anyway.
if (-not $Note) { $Note = $Prefix }
L ("=== suite on $Prefix :: $Note (legs $Legs)")
# The cold legs are three different doors on purpose, and which door works is a measured question, not a constant: an
# ssh-issued shutdown has stalled twice (ul2, then ul113acc-cold1), so the order is a knob. The default keeps the three
# distinct paths the acceptance list asks for.
$modes = @(($ColdModes -split ',' | ForEach-Object { $_.Trim() } | Where-Object { $_ }))
$bad = @($modes | Where-Object { $_.Trim() -notin @('shutdown','detached','shell','console','abl','door') })
if ($bad.Count -or $modes.Count -ne 3) { L ('ColdModes must be three of shutdown,detached,shell,console,abl,door and got: ' + $ColdModes); exit 2 }
for ($n = 1; $n -le 3 -and $Legs -in @('all','colds'); $n++) {
  $argv_ = @("-Marker", "$Prefix-cold$n", "-Name", "$Prefix-cold$n", "-Mode", $modes[$n - 1], "-SshPort", "$SshPort", "-HealthySeconds", "900", "-Port", $ConsolePort)
  if ($Board) { $argv_ += @("-Board", $Board) }
  if ($QuietColds) { $argv_ += @("-Quiet") }
  L "cold$n ($($modes[$n - 1])) start" + $(if ($QuietColds) { " with the user session closed first" } else { "" })
  $rc = OneLeg (Join-Path $D "tooling\native\cold-boot-round.ps1") $argv_
  L ("cold$n exit=" + $rc); if ($rc) { $fail++ }
  if ($rc -eq 3) { if (Try-ParkExit ('cold$n parked on the ' + $modes[$n - 1] + ' door')) { $Legs = 'none' } }
}
for ($r = 1; $r -le 2 -and $Legs -in @('all','switches'); $r++) {
  foreach ($to in 'android', 'macos') {
    L "sw$r -> $to start"
    $rc = OneLeg (Join-Path $D "tooling\native\switch-round.ps1") @("-To", $to, "-WriteMarker", "$Prefix-sw$r-$to", "-Note", $Note, "-DoorWait", "$DoorWait")
    L ("sw$r-$to exit=" + $rc); if ($rc) { $fail++ }
  }
}
if ($Legs -in @('all','switches')) {
  # The owner's acceptance names the switch taken on the tablet itself, not only the one the PC drives through fastboot: the
  # selector's SDAM boot flag, applied and read back by the kext (the installed entry has to carry piano-bootflag-write=1,
  # and check-daily-args is what proves the image about to be written does). One round trip: write on macOS, come back to
  # macOS through HyperOS, read the same file. It makes no sound, so the quiet hours do not hold it.
  $dvt = $Prefix + 'dv1'
  $dvargv = @('-Direction', 'android', '-Tag', $dvt, '-WriteMarker', ($Prefix + '-dv1-android'))
  $dvmarv = @('-Direction', 'macos', '-Tag', $dvt, '-WriteMarker', ($Prefix + '-dv2-macos'), '-MacReadMarker', ($Prefix + '-dv1-android'))
  if ($Board) { $dvargv += @('-Board', $Board); $dvmarv += @('-Board', $Board) }
  L 'dv1 -> android start (the tablet menu, not the PC)'
  $rc = OneLeg (Join-Path $D "tooling\native\device-switch-round.ps1") $dvargv
  L ("dv1-android exit=" + $rc); if ($rc) { $fail++ }
  L 'dv1 -> macos start (back through the tablet menu)'
  $rc = OneLeg (Join-Path $D "tooling\native\device-switch-round.ps1") $dvmarv
  L ("dv1-macos exit=" + $rc); if ($rc) { $fail++ }
}

if ($HardReset -eq 'yes' -and $Legs -in @('all','hard')) {
  $argv_ = @("-Marker", "$Prefix-hard1", "-Dirty", "-SshPort", "$SshPort")
  if ($Board) { $argv_ += @("-Board", $Board) }
  if (-not (Wait-Shell 900)) {
    L "hard: no shell on $Board port $SshPort within 900 s, so the leg would only write FAIL-0 - skipped and counted as a failure"
    $fail++
  } else {
    L "hard reset (mid-write) start"
    $rc = OneLeg (Join-Path $D "tooling\native\hard-reset-round.ps1") $argv_
    L ("hard exit=" + $rc); if ($rc) { $fail++ }
  }
}
if ($Legs -in @('all','switches') -and -not $NoReArm) {
  # The switch leg packs a new selector into boot_a, and a rewritten boot_a comes back slot-successful:a no with five retries.
  # A suite that stops here is a suite that hands the next cold boot a budget that ABL spends, so the acceptance pass ends the way
  # the board has to be found: bit 54 set, retries full, back in macOS (tooling/native/slot-rearm.ps1).
  $argv_ = @('-Board', $Board, '-SshPort', "$SshPort")
  if (-not $Board) { $argv_ = @('-SshPort', "$SshPort") }
  L 'slot re-arm start'
  $rc = OneLeg (Join-Path $D 'tooling\native\slot-rearm.ps1') $argv_
  L ("slot re-arm exit=" + $rc); if ($rc) { $fail++ }
}
if ($Legs -in @('all')) {
  # The instruments that grade what the owner feels rather than measures: the refresh the panel really scans, whether a report
  # from the glass moves the pointer and along which axis, the page's own controls over a clip (and their alpha coverage with
  # -Ramp), the fullscreen animation's frames beside the audio ledger. Leaving them out of the suite is how a choppiness or a
  # mute regression came to be something only the owner noticed. daily-checks keeps the 09:00-22:00 gate on the legs that
  # make sound, so a suite that runs past ten simply logs them as skipped.

  # Before any clock or frame row is believed: does this boot still have a live board-temperature feed? A frozen reading
  # pins the Adreno at 160 MHz through the hard branch, and then the churn rows below measure the governor (the same
  # shape as docs/results-2026-11-29-the-thermal-adc-period-was-holding-the-gpu-at-160-mhz.md, back after a warm reset
  # on 2026-12-05). It reads the capture rather than the board, so it also works when sshd is the thing that is gone.
  $fargv = @('-Tag', $Prefix)
  if ($ConsoleLog -and (Test-Path $ConsoleLog)) { $fargv += @('-Console', $ConsoleLog) }
  $fc = OneLeg (Join-Path $D 'tooling\native\thermal-feed-round.ps1') $fargv
  L ("thermal feed leg exit=" + $fc)
  $argv_ = @('-Tag', ($Prefix + '-daily'), '-SshPort', "$SshPort", '-Audio', '-Pulse', '-Fullscreen', '-Ramp', '-Controls', '-FlipAB', '-FlipRate', '-GlassAB', '-Backdrop', '-Mse', '-FenceAB')
  if ($Board) { $argv_ += @('-Board', $Board) }
  # Before anything is graded, ask the unit which of the fixes under test it actually runs. A leg that measures a driver
  # which never got the code writes a FAIL that reads as the fix failing, and that is exactly how a mute nobody had ever
  # flashed came to be reported to the owner as a relapse.
  $cargv = @('-Tag', ($Prefix + '-carriers'), '-SshPort', "$SshPort")
  if ($Board) { $cargv += @('-Board', $Board) }
  # A capture of this boot's console beats the board's log store, but only when the caller says which capture is this boot's:
  # the resident capture spans reboots, and a driver line from an older boot would read as a fix that is not installed.
  if ($ConsoleLog -and (Test-Path $ConsoleLog)) { $cargv += @('-ConsoleLog', $ConsoleLog); L ('carriers read from the capture ' + $ConsoleLog) }
  L 'carriers start'
  $cc = OneLeg (Join-Path $D 'tooling\native\set-carriers.ps1') $cargv
  L ("carriers exit=" + $cc)
  L 'daily instruments start'
  $rc = OneLeg (Join-Path $D 'tooling\native\daily-checks.ps1') $argv_
  L ("daily instruments exit=" + $rc); if ($rc) { $fail++ }
}
L ("suite done, failures=" + $fail)
exit $fail
