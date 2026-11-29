# The daily instruments, in one unattended pass on the installed set (docs/results-2026-11-29-the-battery-appears-and-the-daily-instruments-run.md
# did these by hand). Read-only except one screenshot in /Users/Shared. Audio is the one leg that makes noise: it runs only with
# -Audio and only between 09:00 and 22:00 local, which is the window the owner asked for.
#   tooling/native/daily-checks.ps1 -Tag ul36 [-Audio] [-Board 192.168.31.98]
param([string]$Board = '192.168.31.98', [int]$SshPort = 2222, [string]$Tag = 'daily', [double]$Gap = 9.09, [switch]$Audio)
$ErrorActionPreference = 'Continue'
Set-Location (Join-Path $PSScriptRoot '..\..')
$KEY = 'retained\backups\usb-dev-key\dev2'
$log = "logs\$Tag-daily.log"
function L([string]$m) { $line = (Get-Date -Format 'HH:mm:ss') + ' | ' + $m; Add-Content -Path $log -Value $line; $line }
function Board([string]$c) {
  (Str (& ssh -p $SshPort -i $KEY -o StrictHostKeyChecking=no -o UserKnownHostsFile=NUL -o BatchMode=yes -o LogLevel=ERROR `
        -o ConnectTimeout=15 -o ServerAliveInterval=5 -o ServerAliveCountMax=3 "root@$Board" $c 2>&1))
}
function Str($b) { ($b | ForEach-Object { "$_" }) -join ' ' }
L "=== daily checks on $Board (gap $Gap s) ==="

# 1. The panel awake and the bytes the DPU is really scanning: a shot of a dark panel is the same ~90 kB black boot frame every time.
L ('shot: ' + (Board 'cd /Users/Shared && rm -f q.png && caffeinate -u -t 8 >/dev/null 2>&1; sleep 1; /usr/local/bin/gop-shot /Users/Shared/q.png 2>&1; ls -l /Users/Shared/q.png'))

# 2. The refresh the driver measured, and the refresh the INTF frame counters measure across $Gap seconds.
$hz = Board 'ioreg -l -c NativeGopDisplay 2>/1dev/null | grep -o "piano-dpu-refresh-hz" -A1 | tail -1'
L ("refresh-hz property: " + $hz)
$s1 = Board 'sysctl -n machdep.piano_dpu_snapshot'
Start-Sleep -Milliseconds ([int]($Gap * 1000))
$s2 = Board 'sysctl -n machdep.piano_dpu_snapshot'
foreach ($intf in 'intf1', 'intf2') {
  $a = [regex]::Match($s1, $intf + '[^\n]*frame[s]? *[:=] *([0-9]+)')
  $b = [regex]::Match($s2, $intf + '[^\n]*frame[s]? *[:=] *([0-9]+)')
  if ($a.Success -and $b.Success) {
    $d = [int64]$b.Groups[1].Value - [int64]$a.Groups[1].Value
    L ("$intf frames " + $a.Groups[1].Value + ' -> ' + $b.Groups[1].Value + ' over ' + $Gap + ' s = ' + [math]::Round($d / $Gap, 2) + ' Hz')
  } else { L "$intf frame counter not found in the snapshot; the snapshot format moved" }
}

# 3. Night Shift: the callbacks macOS made, the PCC macOS last asked for, and what the two DSPP halves actually hold.
L ('night shift calls: ' + (Board 'ioreg -l -c PianoDpu 2>/dev/null | grep -o "piano-dpu-night-shift-matrix-calls" -A1 | tail -1; ioreg -l -c PianoDpu 2>/dev/null | grep -o "piano-dpu-night-shift-correction-calls" -A1 | tail -1'))
L ('pcc asked for: ' + (Board 'ioreg -l -c PianoDpu 2>/dev/null | grep -o "piano-dpu-pcc" -A1 | tail -1'))
L ('dspp in the snapshot: ' + (([regex]::Matches($s2, 'dspp[01][^\n]*') | ForEach-Object { $_.Value }) -join ' // '))
L 'note: a neutral matrix means Night Shift is off in macOS - ask the owner to turn it on (or run the read again after the switch) before calling the path dead'

# 4. Touch: how many frames decoded, and where the bad-frame breakdown lives now (a second console line since 9caa0866).
L ('touch frames decoded: ' + (Board 'ioreg -l -c PianoTouch 2>/dev/null | grep -o "piano-touch-frames" -A1 | tail -1'))
L 'bad-frame breakdown: read "frames bad detail:" in the run console (reread N (M taken back), bad on edge/level/blind, first-diff front/middle/tail/no-whole)'

# 5. The rest of the daily picture: GPU at work, the Data store's state, clean threads and the lossless flip.
L ('gpu: ' + (Board 'sysctl -n machdep.piano_gpu_state machdep.piano_gpu_busy 2>&1'))
L ('data: ' + (Board 'sysctl -n machdep.piano_data_io 2>&1 | head -2'))
L ('display path flags: ' + (Board 'sysctl -n machdep.piano_dpu_clean_threads machdep.native_gop_flip_lossless 2>&1'))
L ('battery: ' + (Board 'pmset -g batt | head -2'))

# 6. The leg that makes sound.
if ($Audio) {
  $h = (Get-Date).Hour
  if ($h -ge 9 -and $h -lt 22) { L ('audio: ' + (Board 'sysctl -n machdep.piano_audio_state 2>&1 | head -2')) }
  else { L "audio: SKIPPED outside 09:00-22:00 (hour $h), which is the owner's window" }
} else { L 'audio: not asked for (-Audio)' }
L '=== daily checks done ==='
