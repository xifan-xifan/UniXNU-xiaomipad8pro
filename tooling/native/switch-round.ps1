# One switch leg, end to end, no buttons and no questions: get to ABL fastboot from whatever
# the tablet is running, flash the other OS into boot_a, reboot, then prove the target came up
# and that the markers written before the switch are still byte-identical.
# Only boot_a is touched; the ESP, userdata, super and metadata are never written here.
#   tooling/native/switch-round.ps1 -To android -ReadMarker ul16-rt2-android -ExpectMd5 f0ed8043... -WriteMarker ul16-rt3-android
#   tooling/native/switch-round.ps1 -To macos   -WriteMarker ul16-rt2-macos -ExpectMd5List "ul15-cold1.txt=5f3d..."
param([Parameter(Mandatory=$true)][ValidateSet('android','macos')][string]$To,
      [string]$WriteMarker = "",
      [string]$ReadMarker = "",
      [string]$ExpectMd5 = "",
      [string[]]$ExpectMd5List = @(),
      [string]$Note = "",
      [string]$Port = "COM5",
      [int]$DoorWait = 0,
      [switch]$AlreadyInFastboot)
$ErrorActionPreference = "Continue"
$D = Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
$PT = Join-Path $D "out\pt33\platform-tools"
$F = Join-Path $PT "fastboot.exe"
$A = Join-Path $PT "adb.exe"
$SERIAL = if ($env:PIANO_SERIAL) { $env:PIANO_SERIAL } else { "7ccdd855" }
# PIANO_MACOS_BOOT_A names the macOS-side boot image when the installed set is the combined selector one:
# that image boots macOS by default and HyperOS on a one-shot flag, so the PC-side path keeps its meaning
# instead of trading the selector away.
$LOADER_IMG = Join-Path $D "out\persistent\boot-piano-macos-persistent-v6-sealed.img"
$LOADER_SHA = "df6d5a18f27054e69a394810e2b4d3452818d428cbed8795ea0b11641c5b1f30"
$SELECTOR_IMG = Join-Path $D "out\persistent\ul145-selector-sealed.img"
$SELECTOR_SHA = "a3dd49b06cefa8e9b78c478735baf7a459ddfec7f44d5171b38925b930102d3d"
$MACOS_IMG = if ($env:PIANO_MACOS_BOOT_A) { if ([IO.Path]::IsPathRooted($env:PIANO_MACOS_BOOT_A)) { $env:PIANO_MACOS_BOOT_A } else { Join-Path $D $env:PIANO_MACOS_BOOT_A } } elseif (Test-Path $SELECTOR_IMG) { $SELECTOR_IMG } else { $LOADER_IMG }
$ANDROID_IMG = Join-Path $D "retained\backups\persistent-boot-20261128-092655-v3k3hmv5\boot_a.img"
# The pin belongs to the image, not to the direction. An install set whose boot_a is the combined selector image needs its
# own, so PIANO_MACOS_BOOT_A_SHA256 travels with PIANO_MACOS_BOOT_A.
$MACOS_SHA = if ($env:PIANO_MACOS_BOOT_A_SHA256) { $env:PIANO_MACOS_BOOT_A_SHA256.Trim().ToLower() } elseif ($MACOS_IMG -eq $SELECTOR_IMG) { $SELECTOR_SHA } else { $LOADER_SHA }
$ANDROID_SHA = "7c444a2d6aa930cd79e2d48c569f6c891fbaff054c63fc85c3a57fb61c660ac2"
$dir = Join-Path $D "logs\switch-rounds"
if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Force -Path $dir | Out-Null }
$name = (Get-Date -Format "MMdd-HHmmss") + "-to-" + $To + $(if ($WriteMarker) { "-" + $WriteMarker } elseif ($ReadMarker) { "-" + $ReadMarker } else { "" })
$log = Join-Path $dir ($name + ".md")
$rows = New-Object Collections.ArrayList
function Flat([string]$s) { return ($s -replace "\s+", " ").Trim() }
function Say([string]$s) {
  $stamp = Get-Date -Format "HH:mm:ss"
  [void]$rows.Add("- " + $stamp + " " + $s)
  Write-Output ($stamp + " " + $s)
  Dump
}
function Dump { [IO.File]::WriteAllLines($log, $rows, (New-Object Text.UTF8Encoding($false))) }
if ($To -eq "macos" -and $env:PIANO_MACOS_BOOT_A -and -not $env:PIANO_MACOS_BOOT_A_SHA256) { Say "ABORT: PIANO_MACOS_BOOT_A replaces the macOS-side boot image, so the built-in pin cannot describe it; set PIANO_MACOS_BOOT_A_SHA256 to that image sha256"; exit 1 }
function FastList { ((& $F devices 2>&1) | Out-String) }
function AdbList { ((& $A devices 2>&1) | Out-String) }
function Sha256File([string]$p) {
  try { return (Get-FileHash -LiteralPath $p -Algorithm SHA256).Hash.ToLower() } catch {
    $h = [Security.Cryptography.SHA256]::Create()
    $fs = [IO.File]::OpenRead($p)
    try { $b = $h.ComputeHash($fs) } finally { $fs.Dispose() }
    return (($b | ForEach-Object { $_.ToString("x2") }) -join "")
  }
}
function Getvar([string]$k) {
  $o = ((& $F -s $SERIAL getvar $k 2>&1) | Out-String)
  if ($o -match ([regex]::Escape($k) + ":\s*(\S+)")) { return $Matches[1] }
  return "?"
}

[void]$rows.Add("# switch round to $To  " + (Get-Date -Format "s"))
if ($Note) { [void]$rows.Add("`nNote: " + $Note) }
[void]$rows.Add("`n## progress")
Dump

# 1. Which side is it on right now?
$side = "none"; $macip = ""
if ((FastList) -match $SERIAL) { $side = "fastboot" }
elseif ((AdbList) -match $SERIAL) { $side = "android" }
else {
  $probe = ((& D:\python3\python.exe (Join-Path $D "tooling\native\find-tablet.py") 2>$null) | Out-String).Trim()
  if ($probe) { $side = "macos at " + (($probe -split "`r?`n")[0]).Trim() }
  if ($probe) { $macip = (($probe -split "`r?`n")[0]).Trim() }
}
Say ("before: tablet side = " + $side)

# 2. Get to ABL fastboot without touching a button.
if ($side -ne "fastboot") {
  if ($side -eq "android") {
    Say ("adb reboot bootloader: " + (Flat ((& $A -s $SERIAL reboot bootloader 2>&1) | Out-String)))
  } elseif ($side -eq "none") {
    Say "ABORT: the tablet answers on adb, fastboot or the Wi-Fi SSH port; it needs a power cycle"
    exit 1
  } else {
    # The console reset restarts without a file-system sync (docs/halt.md:112 - only `shutdown -r` over ssh syncs and unmounts),
    # and the installed set writes the Data store through the write-back cache, so resetting straight out of macOS is a mid-write
    # hard reset against the partition Android also mounts. Flush over ssh and wait until the cache reports clean first.
    $SKEY = Join-Path $D "retained\backups\usb-dev-key\dev2"
    if ($macip) {
      Say ("flushing the Data store over ssh on " + $macip + " before the console reset")
      $clean = $false
      for ($i = 1; $i -le 6; $i++) {
        $r = ((& ssh -n -p 2222 -i $SKEY -o StrictHostKeyChecking=no -o UserKnownHostsFile=$env:TEMP\piano-known-hosts -o BatchMode=yes -o LogLevel=ERROR -o ConnectTimeout=10 "root@$macip" "sync; sysctl -n machdep.piano_data_io 2>&1 | tr -s \"\n\" \" \"" 2>&1) | Out-String)
        # PowerShell names are case-insensitive: this variable was $d, which overwrote $D (the repository root) and turned
        # the next Join-Path into "0\tooling\native\piano-console.ps1". With the write-back cache off the flush always reads
        # dirty=0, so every switch away from macOS lost its console reset and the round died waiting for ABL
        # (ul39-sw1-android 09:57 and ul41-sw1-android 19:30 on 2026-11-30).
        $dirtyNow = ([regex]::Match(($r -replace "\s+", " "), "dirty=(\d+)")).Groups[1].Value
        Say ("flush try " + $i + ": dirty=" + $(if ($dirtyNow) { $dirtyNow } else { "?" }))
        if ($dirtyNow -eq "0") { $clean = $true; break }
        Start-Sleep -Seconds 8
      }
      if (-not $clean) { Say "WARN: the write-back cache still reports dirty pages, so this round resets mid-write" }
    } else {
      Say "WARN: no ssh address for the macOS side, the console reset will be unflushed"
    }
    $console = Join-Path $dir ($name + "-console.txt")
    # The door route (docs/boot-guard.md): a set carrying piano-reset-after=<N> and piano-reset-to=bootloader comes back to ABL
    # by itself, and on such a set the console reset is worse than useless - k27 0081's mark clears the SDAM restart reason and
    # claims it as normal before its own byte lands, so it eats the door's own bootloader intent too (2026-12-05 17:25,
    # docs/results-2026-12-05-the-console-reset-took-the-doors-fastboot-intent-with-it-and-cold2-passed.md). Ask the guard: when
    # it says the deferred door owns the restart, sync on every poll until the board bites and never touch the wire.
    $SK2 = Join-Path $D "retained\backups\usb-dev-key\dev2"
    $guard = ""
    if ($macip) { $guard = ((& ssh -n -p 2222 -i $SK2 -o StrictHostKeyChecking=no -o UserKnownHostsFile=$env:TEMP\piano-known-hosts -o BatchMode=yes -o LogLevel=ERROR -o ConnectTimeout=10 "root@$macip" "sysctl -n machdep.piano_boot_guard 2>&1 | tr -s \"\n\" \" \"" 2>&1) | Out-String) }
    if ($DoorWait -gt 0 -and $guard -match "deferred: piano-reset-after") {
      Say ("a deferred door owns the restart on this set, so the console reset stays in its pocket; waiting up to " + $DoorWait + " s for it to bite, syncing every poll")
      $dwell = (Get-Date).AddSeconds($DoorWait)
      while ((Get-Date) -lt $dwell) {
        if ((FastList) -match $SERIAL) { break }
        if ($macip) { & ssh -n -p 2222 -i $SK2 -o StrictHostKeyChecking=no -o UserKnownHostsFile=$env:TEMP\piano-known-hosts -o BatchMode=yes -o LogLevel=ERROR -o ConnectTimeout=6 "root@$macip" "sync" 2>&1 | Out-Null }
        Start-Sleep -Seconds 10
      }
      if ((FastList) -notmatch $SERIAL) { Say ("FAIL: the deferred door did not bring the tablet to ABL fastboot inside " + $DoorWait + " s"); exit 1 }
      Say ("the door bit: in ABL fastboot at " + (Get-Date -Format HH:mm:ss))
      $doorIn = $true
    }
    if (-not $doorIn) {
      Say ("console reset fastboot on " + $Port + " (captured to " + (Split-Path $console -Leaf) + ")")
      & (Join-Path $D "tooling\native\piano-console.ps1") -Port $Port -Line "reset fastboot" -WaitSeconds 14 -OutFile $console *>$null
      if ($LASTEXITCODE -ne 0) { Say ("ABORT: the console never took the line (exit " + $LASTEXITCODE + ", " + (Flat (Get-Content $console -Raw -ErrorAction SilentlyContinue)) + "); the tablet was not asked for ABL"); exit 5 }
    }
  }
  $until = (Get-Date).AddSeconds(120)
  while ((Get-Date) -lt $until) {
    if ((FastList) -match $SERIAL) { break }
    Start-Sleep -Seconds 2
  }
  if ((FastList) -notmatch $SERIAL) { Say "FAIL: the tablet did not reach ABL fastboot inside 120 s"; exit 1 }
  Say ("in ABL fastboot at " + (Get-Date -Format HH:mm:ss))
}

# 3. Slot state and image identity, both recorded before the write.
Say ("slot a: successful=" + (Getvar "slot-successful:a") + " unbootable=" + (Getvar "slot-unbootable:a") + " retry=" + (Getvar "slot-retry-count:a"))
# slot-retry-count:a is not monotonic on this install: 09:46:38 read retry=5 successful=no, the Android boot after it ended with
# the slot marked successful, and 09:47:17 read retry=6 successful=yes. The second switch to Android on 2026-11-30 began at
# retry=6 with unbootable=no and still never came up, so a spent count is not what stopped that round - the console tail and the
# port census say the bench lost the cable. The refresh below stays for the case it does cover, because ABL starts no kernel at
# all once slot A is unbootable or its count is spent; --set-active=a resets both without writing a partition, the same remedy
# cold-boot-round uses after a stuck round.
$succ = Getvar "slot-successful:a"; $unb = Getvar "slot-unbootable:a"; $retry = Getvar "slot-retry-count:a"
if ($unb -eq "yes" -or ($retry -match "^\d+$" -and [int]$retry -lt 3)) {
  Say ("slot refresh: --set-active=a with unbootable=" + $unb + " retry=" + $retry)
  Say ("slot refresh: " + (Flat ((& $F -s $SERIAL --set-active=a 2>&1) | Out-String)))
  Say ("slot a after refresh: successful=" + (Getvar "slot-successful:a") + " unbootable=" + (Getvar "slot-unbootable:a") + " retry=" + (Getvar "slot-retry-count:a"))
}
$img = if ($To -eq "macos") { $MACOS_IMG } else { $ANDROID_IMG }
$pin = if ($To -eq "macos") { $MACOS_SHA } else { $ANDROID_SHA }
$got = Sha256File $img
Say ("image " + (Split-Path $img -Leaf) + " sha256=" + $got)
if ($got -ne $pin) { Say ("ABORT: sha256 does not match the pin " + $pin); exit 1 }
if ($To -eq "macos") {
  # The pre-UEFI boot-flag reader lives in boot_a's kernel payload, and it is what turns a one-shot flag written
  # inside macOS into a HyperOS boot. A PC-side leg that flashes the loader without it takes the tablet-side menu
  # away quietly, which is how every dv leg of the 2026-12-08 ul175acc2 round came to fail after the 11:03 macos leg.
  $payload = [Text.Encoding]::ASCII.GetString([IO.File]::ReadAllBytes($img))
  $reader = $payload.IndexOf("PIANO-UEFI-SEL1")
  if ($reader -lt 0 -and -not $env:PIANO_ALLOW_SELECTORLESS_BOOT_A) {
    Say ("ABORT: " + (Split-Path $img -Leaf) + " carries no boot-flag reader (PIANO-UEFI-SEL1 absent), so a one-shot flag written in macOS would be ignored: flash it only with PIANO_ALLOW_SELECTORLESS_BOOT_A=1")
    exit 8
  }
  Say ("boot-flag reader at byte " + $reader + " of " + (Split-Path $img -Leaf))
}
Say ("flash boot_a: " + (Flat ((& $F -s $SERIAL flash boot_a $img 2>&1) | Out-String)))
Say ("reboot: " + (Flat ((& $F -s $SERIAL reboot 2>&1) | Out-String)))

# 4. Prove the target came up, read the old marker back, write the new one.
if ($To -eq "android") {
  $a = @((Join-Path $D "tooling\native\android-round.py"))
  if ($ReadMarker) { $a += @("--read", $ReadMarker) }
  if ($ExpectMd5) { $a += @("--expect-md5", $ExpectMd5) }
  if ($WriteMarker) { $a += @("--write", $WriteMarker) }
  $a += @("--boot-wait", "300")
  & D:\python3\python.exe @a
  $rc = $LASTEXITCODE
  if ($rc -and (FastList) -match $SERIAL) {
    # The wait timed out and the tablet is sitting in ABL: that is the spent-retry signature, not a broken Android image.
    Say ("android wait rc=" + $rc + " with the tablet back in ABL fastboot; refreshing the slot and giving boot one more try")
    Say ("slot refresh: " + (Flat ((& $F -s $SERIAL --set-active=a 2>&1) | Out-String)))
    Say ("reboot after refresh: " + (Flat ((& $F -s $SERIAL reboot 2>&1) | Out-String)))
    & D:\python3\python.exe @a
    $rc = $LASTEXITCODE
  }
} else {
  # A macOS leg has to prove something. With no marker to write and nothing to read back it used to call the round PASS a
  # second after the reboot, because wifi-verify.ps1 was handed an empty -Marker and did nothing (12:43:20, glassab-d).
  $marker = $WriteMarker
  if (-not $marker) { $marker = [IO.Path]::GetFileNameWithoutExtension($name) + "-macos" }
  $a = @{ Marker = $marker; Note = $Note; GraceSeconds = 300 }
  if ($ExpectMd5List.Count) { $a["ExpectMd5"] = $ExpectMd5List }
  & (Join-Path $D "tooling\native\wifi-verify.ps1") @a
  $rc = $LASTEXITCODE
}
$verdict = if ($rc -eq 0) { "PASS" } else { "FAIL" }
Say ("target check exit code " + $rc + "  " + $verdict)
if ($rc -ne 0) {
  # Say what the host can see the moment the leg fails. The round at 09:57 on 2026-11-30 said only that boot_completed came
  # back empty, which reads the same whether Android was slow or the bench had lost the cable, and the legs after it had to
  # guess; this line settles it and costs one read-only pass over fastboot, adb, the serial ports and the board address.
  Say (& (Join-Path $D "tooling\native\host-view.ps1") -Fastboot $F -Adb $A -Port $Port -Board $Board)
}
Say ("log -> " + $log)
exit $rc
