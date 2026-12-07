# Read what the console said during the boot that just ended, without touching the installed set: our own UEFI can dump the retained
# XNU console ring (pstore-console=, k27 0055) while it runs from RAM, and that ring survives the reset, so a boot that stopped
# mid-restart still has its last lines - including k27 0131's piano-restart-failover print, which names the halt stage it stopped on.
#   tooling/native/console-witness.ps1 -Tag wit1 [-FromMacos] [-Grep 'piano-restart-failover|panic|halt']
# RAM only: fastboot boot of the dump image, one oem dump, one get_staged, then back to the installed set. Nothing is written,
# and the image itself is a data-persist=0 build, so it never opens the owner's store.
param([string]$Tag = 'wit', [string]$Dump = 'out\ram-dump\boot-piano-macos-ram-A-bundled.img',
      [string]$Serial = '7ccdd855', [string]$Port = 'COM5', [switch]$FromMacos,
      [string]$Grep = 'piano-restart-failover|restarting|panic|PSCI', [string]$Board = '', [int]$SshPort = 2222)
. (Join-Path $PSScriptRoot 'board-up.ps1')
$ErrorActionPreference = 'Continue'
$D = Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
Set-Location $D
$LOG = 'logs\' + $Tag + '-witness.log'
$FB = 'out\pt33\platform-tools\fastboot.exe'
$KEY = 'retained\backups\usb-dev-key\dev2'
$UKH = '-oUserKnownHostsFile=' + (Join-Path $env:TEMP 'piano-known-hosts')
function L([string]$m) { $line = (Get-Date -Format 'HH:mm:ss') + ' | ' + $m; Add-Content -Path $LOG -Encoding ascii -Value $line; $line }
function Raw([string[]]$argv_) { $o = ((& $FB @argv_ 2>&1) | Out-String) -replace '\s+', ' '; L ('  fastboot ' + ($argv_ -join ' ') + ' -> ' + $o.Trim()); return $o }
function Seen([string]$who, [int]$seconds) {
  $end = (Get-Date).AddSeconds($seconds)
  while ((Get-Date) -lt $end) {
    if (((& $FB devices 2>&1) | Out-String) -match [regex]::Escape($who)) { return $true }
    Start-Sleep -Seconds 2
  }
  return $false
}
if (-not (Test-Path $Dump)) { L "no dump image at $Dump (the ram-dump build: tooling/k273/build-k273-image.sh)"; exit 6 }
L ("=== witness $Tag, dump " + (Split-Path -Leaf $Dump))
if ($FromMacos) {
  & (Join-Path $PSScriptRoot 'piano-console.ps1') -Port $Port -Line 'reset fastboot' -WaitSeconds 5 | Out-Null
  if (-not (Seen $Serial 120)) { L 'the board did not reach ABL fastboot; nothing was booted and nothing was written'; exit 7 }
} elseif (-not (Seen $Serial 10)) { L 'the board is not in ABL fastboot and -FromMacos was not given; stopping'; exit 7 }
Raw @('-s', $Serial, 'boot', $Dump) | Out-Null
if (-not (Seen 'piano-uefi' 60)) { L 'our UEFI did not appear on USB: the dump image was refused, or it already moved on'; exit 8 }
Raw @('-s', 'piano-uefi', 'oem', 'dump', '9cb00000', '700000') | Out-Null
$bin = 'logs\' + $Tag + '-xnu.bin'
Raw @('-s', 'piano-uefi', 'get_staged', $bin) | Out-Null
if (-not (Test-Path $bin) -or (Get-Item $bin).Length -lt 100000) { L "no staged dump ($bin): the oem dump or get_staged failed above"; exit 9 }
$txt = 'logs\' + $Tag + '-xnu.txt'
& D:\python3\python.exe tooling\native\xnu-log.py decode $bin > $txt 2>&1
L ('decoded ' + (Get-Item $txt).Length + ' bytes of console into ' + $txt)
$hits = @(Select-String -Path $txt -Pattern $Grep | ForEach-Object { $_.Line.Trim() })
L ('lines matching ' + $Grep + ': ' + $hits.Count)
foreach ($h in ($hits | Select-Object -Last 20)) { L ('  | ' + ($h.Substring(0, [Math]::Min(190, $h.Length)))) }
Raw @('-s', 'piano-uefi', 'reboot') | Out-Null
Start-Sleep -Seconds 15
if (Seen $Serial 120) { Raw @('-s', $Serial, 'reboot') | Out-Null }
else { L 'the board is not in ABL fastboot after the dump image: it may have booted the installed set on its own' }
# Hand the caller a board that answers, not a board that was merely rebooted: the dump image's UEFI may have moved on by itself, and
# the round that called this wants to keep grading without guessing how long the boot takes.
function Answers {
  $seen = ((& D:\python3\python.exe 'tooling\native\find-tablet.py' 2>$null) | Out-String).Trim()
  if (-not $seen) { return $false }
  $addr = (($seen -split "`r?`n")[0]).Trim()
  $SSH = @('-n', '-p', "$SshPort", '-i', $KEY, '-o', 'StrictHostKeyChecking=no', $UKH, '-o', 'BatchMode=yes', '-o', 'LogLevel=ERROR', '-o', 'ConnectTimeout=6')
  return ((((ssh @SSH ('root@' + $addr) $script:UpMarkerAsk 2>&1) | Out-String) -match $script:UpPattern))
}
$ok = $false
for ($i = 0; $i -lt 20 -and -not $ok; $i++) { $ok = Answers; if (-not $ok) { Start-Sleep -Seconds 15 } }
if ($ok) { L 'the installed set answers again over SSH'; exit 0 }
L 'the board did not come back over SSH within 300 s of the witness round'
exit 10
