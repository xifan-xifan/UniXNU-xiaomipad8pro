# The write-free R1 pass the selector write is gated on, taken as one unattended round.
#
# tooling/persist/maint-session.py refuses to write a selector boot_a until someone has seen the signed combined image boot for
# real without writing it (--selector-r1 BOOT_SHA ESP_SHA, maint-session.py:2508), and docs/write-plan-2026-12-05 names what that
# pass has to show: the combined image handing the boot to the UEFI payload, macOS coming up, machdep.piano_bootflag read back at 0.
# `fastboot boot` is one boot only - boot_a keeps its installed bytes - so this round writes nothing to any partition: it writes a
# marker on the Data store (userspace, the same file every cold round writes), asks ABL for fastboot, boots the image from RAM, and
# reads the same marker and the same store back from the macOS that comes up. The board is left where it was found: the reboot at the
# end is an ordinary restart into the boot_a that is already installed.
# What this round learned on 2026-12-07, the hard way: `fastboot boot` of out\persistent\boot-a-combined-ul18-sealed.img
# leaves no channel at all. The board answered in ABL (product: piano), took the 98 MB image, booted it, and then ssh,
# fastboot and the USB-UART all went quiet and stayed quiet for the whole 700 s budget and past it - the payload never
# reached macOS, never parked in a fastboot anyone could talk to, and the console adapter itself came off the host's
# port list. There is no software way back from that state; a long power-button press is. Run this only with a hand next
# to the tablet, and do not treat a `nothing` landing as a retryable round: the retry is physical.
#   tooling/native/selector-r1-probe.ps1 [-Image out\persistent\boot-a-combined-ul18-sealed.img] [-Expect 624535ff...] [-Tag r1]
param([string]$Image = 'out\persistent\boot-a-combined-ul18-sealed.img',
      [string]$Expect = '624535ffcbb689403b296dffe7866f5834d41364040feb0a069bc329ae6e9cd2',
      [string]$Tag = 'r1', [string]$Board = '192.168.31.98', [string]$Port = 'COM5', [int]$WaitMacOS = 700)
$ErrorActionPreference = 'Continue'
Set-Location (Join-Path $PSScriptRoot '..\..')
$LOG = "logs\$Tag-selector-r1.log"
$KEY = 'retained\backups\usb-dev-key\dev2'
$F = 'out\pt33\platform-tools\fastboot.exe'; $ID = '7ccdd855'
function L([string]$m) { $line = (Get-Date -Format 'HH:mm:ss') + ' | ' + $m; Add-Content -Path $LOG -Value $line; $line }
function Str($b) { ($b | ForEach-Object { "$_" }) -join ' ' }
function Board($c) { Str (& ssh -n -p 2222 -i $KEY -o StrictHostKeyChecking=no -o UserKnownHostsFile=$env:TEMP\piano-known-hosts -o BatchMode=yes -o LogLevel=ERROR -o ConnectTimeout=12 -o ServerAliveInterval=5 -o ServerAliveCountMax=3 root@$Board $c 2>&1) }
function InAbl([int]$lim) { $e = (Get-Date).AddSeconds($lim); while ((Get-Date) -lt $e) { if ((Str (& $F devices 2>&1)) -match $ID) { return $true }; Start-Sleep 3 } ; return $false }
function WaitBoard([int]$lim) { $e = (Get-Date).AddSeconds($lim); while ((Get-Date) -lt $e) { if ((Board 'echo R1UP') -match 'R1UP') { return $true }; Start-Sleep 5 } ; return $false }
# The RAM boot has two ways to fail that are worth telling apart, and both are visible from this host without waiting
# out the whole macOS budget: a UEFI payload that never chains leaves the board in a fastboot of its own (the panel goes
# dark and fastboot answers with a piano-uefi name), and a payload that does not answer leaves no device and no ssh. The
# wait therefore reports where the board actually landed, because a round that only says macOS did not arrive cannot be
# acted on: the first case is a selector that stops before the chain, the second is a boot image nobody handed off.
function LandedWhere([int]$lim) {
  $e = (Get-Date).AddSeconds($lim)
  while ((Get-Date) -lt $e) {
    if ((Board 'echo R1UP') -match 'R1UP') { return 'macos' }
    $d = (Str (& $F devices 2>&1))
    if ($d -match 'piano-uefi') { return 'piano-uefi fastboot' }
    if ($d -match $ID) { return 'fastboot' }
    Start-Sleep 4
  }
  return 'nothing'
}
# A board left in fastboot is a board the owner has to fix by hand, so the failure path after the RAM boot puts it back
# on the boot_a that is installed before the round exits.
function RebootFastboot {
  $d = (Str (& $F devices 2>&1))
  $m = [regex]::Match($d, '([0-9A-Za-z-]{6,})\s+fastboot')
  if ($m.Success) { return ((Str (& $F -s $m.Groups[1].Value reboot 2>&1)) -replace '\s+', ' ') }
  return 'no fastboot device to reboot'
}
L "=== selector R1 (no writes): $Image"
if (-not (Test-Path $Image)) { L "FAIL: $Image is not here"; exit 2 }
$have = (Get-FileHash $Image -Algorithm SHA256).Hash.ToLower()
if ($have -ne $Expect) { L "FAIL: the image hashes $have, the plan says $Expect - nothing is booted from an image this round cannot name"; exit 2 }
L ("image: $have (matches the write plan)")
if (-not (WaitBoard 120)) { L 'FAIL: the board does not answer ssh, so there is no macOS to leave and no marker to carry'; exit 3 }
$before = (Board 'sysctl -n kern.boottime; sysctl -n machdep.piano_bootflag 2>&1; sysctl -n kern.bootargs') -replace '\s+', ' '
L ("before: $before")
$mk = (Board "mkdir -p /Users/piano/Piano-marks; printf 'PIANO-$Tag-r1-20261206\n' > /Users/piano/Piano-marks/$Tag-r1.txt; sync; md5 -q /Users/piano/Piano-marks/$Tag-r1.txt; date +%s")
# Board() joins the remote lines with spaces, so the marker read arrives as one line: the md5 and the epoch have to be
# picked out of it by shape, not by position in a split that never happens.
$want = [regex]::Match($mk, '([0-9a-f]{32})').Groups[1].Value
$preEpoch = [regex]::Match($mk, '(1[0-9]{9})').Groups[1].Value
if ($want -notmatch '^[0-9a-f]{32}$') { L "FAIL: the marker did not land: $(Str $mk)"; exit 3 }
L ("marker: $want at epoch $preEpoch")
Start-Process 'C:\WINDOWS\System32\WindowsPowerShell\v1.0\powershell.exe' -WindowStyle Hidden -ArgumentList '-NoProfile','-ExecutionPolicy','Bypass','-File','tooling/native/capture-com.ps1','-OutFile',"logs\$Tag-r1-com.log",'-Seconds','600' | Out-Null
Start-Sleep 3
L ('into ABL: ' + (((& tooling\native\piano-console.ps1 -Port $Port -Line 'reset fastboot' -WaitSeconds 25 -OutFile "logs\$Tag-r1-trigger.txt" 2>&1) | ForEach-Object { "$_" }) -join ' '))
if (-not (InAbl 200)) { L 'FAIL: the tablet never answered in fastboot'; exit 4 }
L ('fastboot: ' + ((Str (& $F -s $ID getvar product 2>&1)) -replace ' Finished.*', ''))
L ('booting from RAM (this writes nothing): ' + ((Str (& $F -s $ID boot $Image 2>&1)) -replace '\s+', ' '))
$landed = LandedWhere $WaitMacOS
if ($landed -ne 'macos') {
  L ("FAIL: the RAM boot landed in " + $landed + " instead of macOS after $WaitMacOS s - the console says: " + (((Get-Content "logs\$Tag-r1-com.log" -Tail 6 -EA SilentlyContinue) -join ' / ') -replace '\s+', ' '))
  L ('putting the board back on the installed boot_a: ' + (RebootFastboot))
  if (-not (WaitBoard $WaitMacOS)) { L 'WARN: the board is still in the state the RAM boot left it in and needs a hand' } else { L 'back on the installed line' }
  L 'r1: FAIL'
  exit 5
}
$after = (Board "date '+%F %T'; sysctl -n kern.boottime; sysctl -n machdep.piano_bootflag 2>&1; md5 -q /Users/piano/Piano-marks/$Tag-r1.txt; sysctl -n kern.bootargs") -replace '\s+', ' '
L ("after: $after")
$ok = $true
$bt = [regex]::Match($after, 'sec = (\d+)').Groups[1].Value
if (-not $bt -or [int64]$bt -le [int64]$preEpoch) { L 'FAIL: the boot that answered is not a new one'; $ok = $false }
$md5 = [regex]::Match($after, '([0-9a-f]{32})').Groups[1].Value
if ($md5 -ne $want) { L "FAIL: the Data store came back without the marker ($md5)"; $ok = $false }
$flag = [regex]::Match($after, 'machdep\.piano_bootflag[^0-9-]*(-?\d+)').Groups[1].Value
if ($flag -ne '0') { L "FAIL: machdep.piano_bootflag reads $flag, the pass asks for 0"; $ok = $false }
if (-not $ok) { L 'r1: FAIL'; exit 6 }
L "r1: PASS - $have booted from RAM, handed the boot to the UEFI payload, and macOS came up on the installed store with the boot flag read back at 0"
L ('the two digests --selector-r1 wants: boot ' + $have + ' and the ESP hash read from the medium by maint-session map/backup')
L ('leaving the board on the installed boot_a: ' + ((Board '/sbin/shutdown -r now r1-probe-done') -replace '\s+', ' '))
if (-not (WaitBoard $WaitMacOS)) { L 'WARN: the board is still coming back after the restart this round asked for' } else { L 'back on the installed line' }
L '=== selector R1 done'
