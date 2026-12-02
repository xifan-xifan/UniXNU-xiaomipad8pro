<#
  Read the frame rate as a pair: what the compositor is pacing the app at, and what the panel was shown.
  The DPU's own counters are the second half - `clean: shown` is flips plus reshows, i.e. every presentation the
  display driver accepted, and `skip` counts the refreshes where the verified write-combine check found nothing new.
  The snapshot's `m2 ... latched` field is `cleanFull` under the label and is not a presentation count, which is why
  this script reads `shown` (docs/results-2026-12-03-the-glass-scans-at-119-97-hz-while-the-compositor-latches-sixty-on-one-saturated-core.md).

    tooling/native/glass-rate-pair.ps1                       # 60 s of animation on the panel display
    tooling/native/glass-rate-pair.ps1 -Seconds 120 -Load 32
#>
param([string]$Board = '192.168.31.98', [int]$SshPort = 2222, [string]$Tag = 'pair1',
       [ValidateRange(60, 600)][int]$Seconds = 60, [ValidateRange(0, 512)][int]$Load = 16)
$ErrorActionPreference = 'Continue'
Set-Location $PSScriptRoot\..\..
$KEY = Join-Path (Get-Location) 'retained\backups\usb-dev-key\dev2'
$KHS = '-oUserKnownHostsFile=' + (Join-Path (Get-Location) '.tmp-known-hosts')
function Board($c) { (ssh -n -p $SshPort -i $KEY -o StrictHostKeyChecking=no $KHS -o BatchMode=yes -o LogLevel=ERROR -o ConnectTimeout=12 ('root@' + $Board) $c 2>$null) -join ' ' }
function L($m) { $line = ('{0:HH:mm:ss} | {1}' -f (Get-Date), $m); Write-Output $line; Add-Content -Path ("logs\" + $Tag + '-pair.log') -Value $line }
function Shown { $s = Board 'sysctl -n machdep.piano_dpu_snapshot'; if ($s -match 'clean: shown (\d+) maps (\d+) evictions (\d+) passes (\d+) init (\d+) skip (\d+)') { @{shown = [int64]$Matches[1]; skip = [int64]$Matches[6]} } }
function Ws { (Board "ps -Ao pcpu,comm | awk '/WindowServer/{print `$1; exit}'") }
Remove-Item ("logs\" + $Tag + '-pair.log') -ErrorAction SilentlyContinue
L ('pair on ' + $Board + ': ' + $Seconds + ' s of animation at load ' + $Load)
$b0 = Shown; $w0 = Ws
$clock = [diagnostics.stopwatch]::StartNew()
$probe = Board ("cd /Users/Shared; launchctl asuser 501 sudo -u piano /Users/Shared/piano-frametime --fps 120 --seconds $Seconds --load $Load >/tmp/ft-$Tag.json 2>/tmp/ft-$Tag.err; grep -E '^presented' /tmp/ft-$Tag.err | tail -1")
$elapsed = $clock.Elapsed.TotalSeconds
$b1 = Shown; $w1 = Ws; $probeLine = ($probe -replace '\s+', ' ')
L ('probe: ' + $(if ($probeLine) { $probeLine } else { 'no presented line (the probe exits 1 when its capture is not valid)'}))
$ftj = Join-Path (Get-Location) ('logs\ft-' + $Tag + '.json')
& scp -P $SshPort -i $KEY -o StrictHostKeyChecking=no $KHS -o BatchMode=yes -o LogLevel=ERROR ('root@' + $Board + ":/tmp/ft-$Tag.json") $ftj 2>&1 | Out-Null
if (Test-Path $ftj) {
  try {
    $oj = Get-Content $ftj -Raw | ConvertFrom-Json
    $d = $oj.display_link_target
    L ('compositor target: ' + [math]::Round([double] $d.cadence_hz, 2) + ' Hz, p50/p99 ' + [math]::Round([double] $d.p50_ms, 2) + '/' + [math]::Round([double] $d.p99_ms, 2) + ' ms, ' + $d.missed_vsync + ' missed vsyncs, ' + $oj.counts.submitted + ' frames submitted behind ' + $oj.counts.backing_surfaces + ' surfaces')
  } catch { L ('probe json unreadable: ' + $_.Exception.Message) }
}
if ($b0 -and $b1) {
  $dShown = $b1.shown - $b0.shown; $dSkip = $b1.skip - $b0.skip
  L ('glass shown: ' + $dShown + ' presentations in ' + [math]::Round($elapsed, 1) + ' s = ' + [math]::Round($dShown / $elapsed, 2) + ' Hz, plus ' + $dSkip + ' refreshes skipped as unchanged')
  L ('windowserver: ' + $w0 + ' % before, ' + $w1 + ' % after')
} else { L 'glass shown: the snapshot did not carry the clean line' }
