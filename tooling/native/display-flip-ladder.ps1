# Display-knob ladder: flips the three root knobs that a pointer-drag flicker could come from, one stage at a time,
# and timestamps every stage so the owner's "it stopped around ..." maps onto a setting instead of a guess.
# Nothing here survives a reboot: each stage is a live sysctl write, and the last stage restores the installed set.
#   tooling/native/display-flip-ladder.ps1 -Tag ul95
param([string]$Board = '192.168.31.98', [int]$SshPort = 2222, [string]$Tag = 'flip', [int]$Seconds = 30)
$ErrorActionPreference = 'Continue'
Set-Location (Join-Path $PSScriptRoot '..\..')
$KEY = 'retained\backups\usb-dev-key\dev2'
$log = "logs\$Tag-ladder.log"
function L([string]$m) { $line = (Get-Date -Format 'HH:mm:ss') + ' | ' + $m; Add-Content -Path $log -Value $line; $line }
function Board([string]$c) {
  ((& ssh -n -p $SshPort -i $KEY -o StrictHostKeyChecking=no -o UserKnownHostsFile=$env:TEMP\piano-known-hosts -o BatchMode=yes -o LogLevel=ERROR `
        -o ConnectTimeout=15 -o ServerAliveInterval=5 -o ServerAliveCountMax=3 "root@$Board" $c 2>&1) | ForEach-Object { "$_" }) -join ' '
}
$READ = 'sysctl machdep.piano_dpu_clean_skip machdep.native_gop_flip_lossless machdep.native_gop_display_copy_threads'
$stages = @(
  @{ n = 'S1 as installed (clean_skip=1, direct flips on, 6 copy threads)'; s = '' },
  @{ n = 'S2 strict aperture cleans at flip step 4 (clean_skip=0)';          s = 'sysctl machdep.piano_dpu_clean_skip=0' },
  @{ n = 'S3 nothing offered as a flip: every frame copied (clean_skip=1, flip_lossless=0)'; s = 'sysctl machdep.piano_dpu_clean_skip=1 machdep.native_gop_flip_lossless=0' },
  @{ n = 'S4 restored (clean_skip=1, flip_lossless=1)';                     s = 'sysctl machdep.native_gop_flip_lossless=1' }
)
L "=== ladder $Tag on $Board, $Seconds s a stage (drag a window the whole time)"
foreach ($st in $stages) {
  L ("STAGE " + $st.n)
  if ($st.s) { L ('   set -> ' + (Board $st.s)) }
  L ('   now ' + (Board $READ))
  Start-Sleep -Seconds $Seconds
}
L 'ladder done; the installed set is back in place'
