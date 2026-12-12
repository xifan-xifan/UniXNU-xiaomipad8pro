# One leg on its own, so the cadence gate can be run without the rest of the daily pass:
#   tooling/native/presentation-band-check.ps1 -Board 169.254.26.249 [-Tag bandN] [-Runs 2]
# Two (or -Runs) runs of the submit-load probe through the board's own LaunchAgent, scored by
# tooling/native/presentation-band/presentation-band.py, and one PASS/FAIL line. The gate is the 2026-12-12 control set
# (link 29.2-33.6 Hz, park p50 22-24 ms at voted 160 MHz) with the measured 14 percent run-to-run spread allowed on top of the lower
# end: link must stay at or above 26 Hz, and the drawable wait at or under 30 ms where the board's probe reports one (schema 3).
param([string]$Board = '192.168.31.98', [int]$SshPort = 2222, [string]$Tag = 'band', [int]$Runs = 2, [switch]$Quiet)
$ErrorActionPreference = 'Continue'
Set-Location (Join-Path $PSScriptRoot '..\..')
$KEY = 'retained\backups\usb-dev-key\dev2'
$KH = Join-Path $env:TEMP 'piano-known-hosts'
$label = ($Tag -replace '[^A-Za-z0-9]', '')
$dir = '.shots\ft\' + $label
function Str($b) { ($b | ForEach-Object { "$_" }) -join ' ' }
function Board1([string]$c) {
  (Str (& ssh -n -p $SshPort -i $KEY -o StrictHostKeyChecking=no -o UserKnownHostsFile=$KH -o BatchMode=yes -o LogLevel=ERROR `
        -o ConnectTimeout=15 -o ServerAliveInterval=5 -o ServerAliveCountMax=3 "root@$Board" $c 2>&1))
}
. (Join-Path $PSScriptRoot 'board-follow.ps1')
$live = Resolve-LiveBoard $Board $SshPort
if (-not $Quiet -and $live -ne $Board) { 'board: now at ' + $live }
$Board = $live
Remove-Item $dir -Recurse -Force -ErrorAction SilentlyContinue
New-Item -ItemType Directory -Force -Path $dir | Out-Null
& scp -P $SshPort -i $KEY -o StrictHostKeyChecking=no -o UserKnownHostsFile=$KH -q tooling\native\presentation-band\presentation-band.sh ("root@" + $Board + ":/Users/Shared/") 2>&1 | Out-Null
$ran = Board1 ('sh /Users/Shared/presentation-band.sh ' + $Runs + ' ' + $label + ' 2>&1 | tail -2')
foreach ($f in @('run1.json', 'run2.json', 'run1.gpu-after.txt', 'run2.gpu-after.txt', 'run3.json', 'run3.gpu-after.txt')) {
  & scp -P $SshPort -i $KEY -o StrictHostKeyChecking=no -o UserKnownHostsFile=$KH -q ("root@" + $Board + ":/Users/Shared/" + $label + "-band/" + $f) $dir 2>&1 | Out-Null
}
$score = (& python tooling\native\presentation-band\presentation-band.py $dir 2>&1) -join "`n"
$links = @([regex]::Matches($score, 'link ([0-9.]+) latches', 'Singleline') | ForEach-Object { [double]$_.Groups[1].Value })
if ($links.Count -lt $Runs) { 'band UNKNOWN: ' + $links.Count + ' of ' + $Runs + ' runs scored | ' + $ran; exit 2 }
# A run whose window was covered is not a slow boot, it is no boot at all: the layer never reached the panel, so the drawables never
# queued (park 0.1 ms) and the link free-ran at the requested rate. Score those and the gate passes the worst desktop imaginable.
$occluded = @([regex]::Matches($score, ' OCCLUDED', 'Singleline')).Count
if ($occluded) { 'band UNKNOWN: ' + $occluded + ' run(s) ran with the probe window covered, so nothing reached the panel - close the fullscreen app and run again'; exit 2 }
$parks = @([regex]::Matches($score, 'park p50 ([0-9.]+) ms', 'Singleline') | ForEach-Object { [double]$_.Groups[1].Value })
$voted = @([regex]::Matches($score, 'voted ([0-9]+) MHz', 'Singleline') | ForEach-Object { $_.Groups[1].Value } | Select-Object -Unique)
$worst = ($links | Measure-Object -Minimum).Minimum
$park = if ($parks.Count) { ($parks | Measure-Object -Maximum).Maximum } else { -1 }
$gate = if ($worst -lt 26) { 'FAIL' } elseif ($park -gt 30) { 'FAIL' } else { 'PASS' }
$parkText = if ($park -ge 0) { ('{0:N1}' -f $park) + ' ms' } else { 'no schema-3 probe on the board' }
'band ' + $gate + ': link ' + (($links | ForEach-Object { '{0:N1}' -f $_ }) -join ', ') + ' Hz, park p50 ' + $parkText + ', voted ' + ($voted -join '/') + ' MHz (gate link>=26 Hz, park<=30 ms)'
if ($gate -eq 'PASS') { exit 0 } else { exit 1 }
