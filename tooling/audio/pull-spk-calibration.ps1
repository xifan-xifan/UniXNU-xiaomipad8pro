# Pull the two files the speaker-protection graph needs from the tablet's own Android, and extract them.
#
# Why this exists: PianoAudio builds the protection graph only when it is given spk-prot.bin (the FSADSP SP_RX/SP_TX
# parameters, from the stock ACDB) and spk-re25.bin (this unit's four Re25, from the persist partition). Neither is in
# this repository or in the upstream author's distribution (docs/drivers/audio.md 12); both are on the device.
# /odm is world-readable, so the ACDB comes with plain adb. /persist is not, so the Re25 file is *tried* through the
# paths the stock audio stack names, and a refusal is reported as a refusal instead of silently building without it.
#
# Binary transfer: `adb exec-out cat` is unsafe through a PowerShell pipe, so every file is copied to
# /data/local/tmp on the device (world-writable for the shell user) and brought over with `adb pull`.
#
#   tooling/audio/pull-spk-calibration.ps1                       # wait for adb, pull, extract into OUT
#   tooling/audio/pull-spk-calibration.ps1 -Serial 7ccdd855      # when several devices are attached
param([string]$Adb = '', [string]$Out = '', [string]$Serial = '', [int]$WaitSeconds = 300)
$ErrorActionPreference = 'Continue'
$D = Split-Path (Split-Path $PSScriptRoot -Parent) -Parent      # tooling/audio -> repo root
if (-not $Adb) { $Adb = Join-Path $D 'out\pt33\platform-tools\adb.exe' }
if (-not $Out) { $Out = Join-Path $D 'out\audio-cal' }
if (-not (Test-Path $Adb)) { "no adb at $Adb"; exit 1 }
New-Item -ItemType Directory -Force -Path $Out | Out-Null
function T([string]$m) { (Get-Date -Format 'HH:mm:ss') + ' ' + $m }
function A([string[]]$a) { ((& $Adb @a 2>&1) | Out-String).Trim() }
A @('start-server')
$dev = ''
$deadline = (Get-Date).AddSeconds($WaitSeconds)
while ((Get-Date) -lt $deadline) {
  foreach ($ln in ((A @('devices')) -split "`r?`n")) {
    $p = $ln.Split([char]9)
    if ($p.Count -eq 2 -and $p[1].Trim() -eq 'device') { $dev = $p[0].Trim(); break }
  }
  if ($dev) { break }
  Start-Sleep -Seconds 5
}
if (-not $dev) { (T 'no adb device (is the tablet booted into Android, with USB debugging on?)'); exit 1 }
if ($Serial -and ($Serial -ne $dev)) { (T "adb sees $dev, expected $Serial"); exit 1 }
$S = @('-s', $dev)
T ("serial = $dev")
T ('build  = ' + (A ($S + @('shell', 'getprop', 'ro.build.display.id'))))
T ('model  = ' + (A ($S + @('shell', 'getprop', 'ro.product.model'))))
function PullRemote([string]$remote, [string]$local) {
  $tmp = '/data/local/tmp/' + (Split-Path $local -Leaf)
  $r = A ($S + @('shell', 'cp', $remote, $tmp))
  if ($r -match 'Permission denied|No such file|Is a directory') { T ("  refused: $remote -> $r"); return $false }
  $r = A ($S + @('pull', $tmp, $local))
  if (-not (Test-Path $local)) { T ("  pull failed: $remote -> $r"); return $false }
  T ("  got $local (" + (Get-Item $local).Length + ' bytes)')
  return $true
}
$acdb = Join-Path $Out 'Mi_acdb_cal.acdb'
$found = @()
foreach ($p in @('/odm/etc/acdbdata/Mi/Mi_acdb_cal.acdb', '/odm/etc/acdbdata/MI/Mi_acdb_cal.acdb', '/vendor/etc/acdbdata/Mi/Mi_acdb_cal.acdb')) {
  $ls = A ($S + @('shell', 'ls', $p))
  if ($ls -and ($ls -notmatch 'No such file')) { $found += $p }
}
if (-not $found) {
  $glob = A ($S + @('shell', 'sh -c "ls /odm/etc/acdbdata/*/Mi*acdb*.acdb 2>/dev/null | head -5"'))
  T ("glob: " + ($glob -replace "`r?`n", ' '))
  $found = @($glob -split "`r?`n" | Where-Object { $_ -and ($_ -notmatch 'No such') })
}
if (-not $found) { T 'no ACDB found; the tablet is not in Android or the layout differs'; exit 1 }
T ('acdb candidates: ' + ($found -join ' '))
if (-not (PullRemote $found[0] $acdb)) { exit 1 }
$rdc = Join-Path $Out 'fsalgo_rdc.bin'
$got = $false
foreach ($p in @('/mnt/vendor/persist/sound_trigger/fsalgo_rdc.bin', '/persist/sound_trigger/fsalgo_rdc.bin',
                 '/mnt/vendor/persist/audio/fsalgo_rdc.bin', '/persist/audio/fsalgo_rdc.bin')) {
  if (PullRemote $p $rdc) { $got = $true; break }
}
if (-not $got) {
  $hit = A ($S + @('shell', 'sh -c "find /mnt/vendor/persist /persist -name ''fsalgo*'' 2>/dev/null | head -5"'))
  T ('persist search: ' + ($hit -replace "`r?`n", ' '))
  $one = @($hit -split "`r?`n" | Where-Object { $_ -match '/fsalgo' })[0]
  if ($one) { $got = PullRemote $one $rdc }
}
$py = 'D:\python3\python.exe'
if (-not (Test-Path $py)) { $py = 'python' }
& $py (Join-Path $D 'tooling\audio\spk-prot-extract.py') params $acdb (Join-Path $Out 'spk-prot.bin')
if ($got) { & $py (Join-Path $D 'tooling\audio\spk-prot-extract.py') re25 $rdc (Join-Path $Out 'spk-re25.bin') }
else { T 'no Re25: the protection graph still cannot be built; only spk-prot.bin is ready' }
foreach ($f in @('spk-prot.bin', 'spk-re25.bin')) {
  $p = Join-Path $Out $f
  if (Test-Path $p) { T ($f + ': sha256 ' + (Get-FileHash -Algorithm SHA256 $p).Hash.ToLower() + ' -> copy it to private/audio on the build host') }
}
