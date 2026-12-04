# Collect NativeGopDisplay's own per-swap hop report: programmed -> copy thread -> GPU fence -> flip latched -> jobDoneAction.
# That splits the swap's round trip into the four places the measured 1.5-period cycle can live, so a pipelining change aims at
# the hop that is long instead of the one that looks likely. The report is printed from swap_begin_gated(), at most once every
# ten seconds and only while swaps are beginning, so the capture has to run during the animation - a capture of the shutdown
# catches the boot log and none of the report (tried 2026-12-04 01:26, logs/usb-console/ul95hop-boot0-com.log).
#   tooling/native/hop-report.ps1 [-Tag hop1] [-ProbeSeconds 120]
param([string]$Board = '192.168.31.98', [int]$SshPort = 2222, [string]$Tag = 'hop', [int]$ProbeSeconds = 90, [int]$BootSeconds = 600)
. (Join-Path $PSScriptRoot 'board-up.ps1')
$ErrorActionPreference = 'Continue'
Set-Location (Join-Path $PSScriptRoot '..\..')
$KEY = 'retained\backups\usb-dev-key\dev2'
$log = "logs\$Tag-hop.log"
function L([string]$m) { $line = (Get-Date -Format 'HH:mm:ss') + ' | ' + $m; Add-Content -Path $log -Value $line; $line }
function Board([string]$c) {
  ((& ssh -n -p $SshPort -i $KEY -o StrictHostKeyChecking=no -o UserKnownHostsFile=$env:TEMP\piano-known-hosts -o BatchMode=yes -o LogLevel=ERROR `
        -o ConnectTimeout=8 -o ServerAliveInterval=5 -o ServerAliveCountMax=3 "root@$Board" $c 2>&1) | ForEach-Object { "$_" }) -join ' '
}
function Wait-Board([int]$limit) {
  $end = (Get-Date).AddSeconds($limit)
  while ((Get-Date) -lt $end) { if ((Board $script:UpMarkerAsk) -match $script:UpPattern) { return $true }; Start-Sleep -Seconds 15 }
  return $false
}
$GUI = 'launchctl asuser 501 sudo -u piano '
L "=== hop report ${Tag}: capturing while the probe animates, because that is when the report prints"
if (-not (Wait-Board $BootSeconds)) { L 'FAIL: no ssh before the limit'; exit 1 }
Start-Sleep -Seconds 45
if ((Board 'pgrep -x Finder') -notmatch '\d') { L 'FAIL: no Aqua session, the probe would run without a WindowServer'; exit 1 }
$cap = "logs\usb-console\$Tag-com.log"
$p = Start-Process -FilePath powershell.exe -ArgumentList ('-NoProfile','-ExecutionPolicy','Bypass','-File','tooling\native\capture-com.ps1','-OutFile',(Join-Path (Get-Location) $cap),'-Seconds',($ProbeSeconds + 90).ToString()) `
      -WorkingDirectory (Get-Location) -WindowStyle Hidden -PassThru
L ("capture pid=$($p.Id) -> $cap")
Start-Sleep -Seconds 5
$shown0 = [regex]::Match((Board "sysctl -n machdep.piano_dpu_snapshot | grep -o -E 'clean: shown [0-9]+'"), 'shown (\d+)').Groups[1].Value
$probe = Board ('cd /Users/Shared; ' + $GUI + '/Users/Shared/piano-frametime --fps 120 --seconds ' + $ProbeSeconds + ' --load 16 >/tmp/ft-' + $Tag + '.json 2>&1; echo DONE')
$shown1 = [regex]::Match((Board "sysctl -n machdep.piano_dpu_snapshot | grep -o -E 'clean: shown [0-9]+'"), 'shown (\d+)').Groups[1].Value
L ('probe: ' + ($probe -replace '\s+',' ') + '; glass ' + ([int64]$shown1 - [int64]$shown0) + ' presentations during the leg')
while (Get-Process -Id $p.Id -ErrorAction SilentlyContinue) { Start-Sleep -Seconds 5 }
if (Test-Path $cap) {
  $lines = @(Get-Content $cap -ErrorAction SilentlyContinue | Where-Object { $_ -match 'four hops|swaps completed once|at most|jobs left undrawn|newer swap was queued' })
  L ("report lines in $cap : " + $lines.Count)
  foreach ($x in ($lines | Select-Object -Last 12)) { L ('   ' + ($x -replace '\s+', ' ')) }
} else { L "no capture at $cap" }
L 'hop report done'
