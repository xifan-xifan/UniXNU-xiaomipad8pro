# Cadence ladder: measure the frame rate the glass actually gets under each flip-mode setting, one stage at a time.
# The desktop's own cadence is the number the owner feels as smoothness (docs/drivers/native-gop-display.md 5a), and a
# live sysctl is the only way to compare settings without a flash, so every stage measures and the last stage restores.
#   tooling/native/cadence-ladder.ps1 [-Tag ul95] [-Seconds 30]
param([string]$Board = '192.168.31.98', [int]$SshPort = 2222, [string]$Tag = 'cadence', [int]$Seconds = 60)
# piano-frametime refuses --seconds below 60, and it exits with its usage line rather than measuring, so a shorter
# request would silently produce '0 presentations in 0.4 s' at every stage (logs/ul95now-cadence-ladder.log 02:25).
if ($Seconds -lt 60) { $Seconds = 60 }
$ErrorActionPreference = 'Continue'
Set-Location (Join-Path $PSScriptRoot '..\..')
$KEY = 'retained\backups\usb-dev-key\dev2'
$log = "logs\$Tag-cadence-ladder.log"
function L([string]$m) { $line = (Get-Date -Format 'HH:mm:ss') + ' | ' + $m; Add-Content -Path $log -Value $line; $line }
function Board([string]$c) {
  ((& ssh -n -p $SshPort -i $KEY -o StrictHostKeyChecking=no -o UserKnownHostsFile=$env:TEMP\piano-known-hosts -o BatchMode=yes -o LogLevel=ERROR `
        -o ConnectTimeout=15 -o ServerAliveInterval=5 -o ServerAliveCountMax=3 "root@$Board" $c 2>&1) | ForEach-Object { "$_" }) -join ' '
}
function Shown([string]$snap) { if ($snap -match 'clean: shown (\d+)') { return [int64]$Matches[1] } ; return -1 }
$READ = 'sysctl machdep.piano_dpu_clean_skip machdep.native_gop_flip_lossless'
$GUI = 'launchctl asuser 501 sudo -u piano '
$stages = @(
  @{ n = 'S1 as installed: direct flips'; s = 'sysctl machdep.piano_dpu_clean_skip=1; sysctl machdep.native_gop_flip_lossless=1' },
  @{ n = 'S2 every frame copied: flip_lossless=0'; s = 'sysctl machdep.native_gop_flip_lossless=0' },
  @{ n = 'S3 restored: direct flips'; s = 'sysctl machdep.native_gop_flip_lossless=1' }
)
L "=== cadence ladder $Tag on $Board, $Seconds s a stage (the probe animates its own window)"
foreach ($st in $stages) {
  if ($st.s) { [void](Board $st.s) }
  L ('STAGE ' + $st.n + ' -> ' + ((Board $READ) -replace '\s+', ' '))
  $ws0 = (Board 'ps -Ao pcpu,comm | awk ''/WindowServer/{print $1; exit}''')
  $g0 = Shown (Board 'sysctl -n machdep.piano_dpu_snapshot')
  $sw = [diagnostics.stopwatch]::StartNew()
  [void](Board ('cd /Users/Shared; ' + $GUI + '/Users/Shared/piano-frametime --fps 120 --seconds ' + $Seconds + ' --load 16 >/tmp/ft-' + $Tag + '-' + $st.n.Substring(0,2) + '.json 2>&1'))
  $el = $sw.Elapsed.TotalSeconds
  $g1 = Shown (Board 'sysctl -n machdep.piano_dpu_snapshot')
  $ws1 = (Board 'ps -Ao pcpu,comm | awk ''/WindowServer/{print $1; exit}''')
  if ($g0 -ge 0 -and $g1 -ge 0) {
    L ('   glass: ' + ($g1 - $g0) + ' presentations in ' + [math]::Round($el, 1) + ' s = ' + [math]::Round((($g1 - $g0) / $el), 2) + ' Hz; WindowServer CPU ' + $ws0 + ' -> ' + $ws1 + ' %')
  } else { L '   glass: no shown counter in the snapshot' }
}
L 'ladder done; the installed set is back in place'
