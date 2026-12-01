# Measure what one swap costs, the way docs/swap-cost-experiment.md asks for it, in one boot and without a person at the tablet.
# The row that started this is a desktop at 57.61 Hz while WindowServer burns 43.7 % CPU, against 119.42 Hz at rest with the
# browsers killed, so the cost of a full-screen presenting surface is about one extra vsync per frame. Which half pays - GPU
# throughput, the clean-skip check, or the swap's completion timing - is decided by three numbers this script puts side by
# side: the interval histogram, the per-second difference of machdep.piano_dpu_snapshot (shown, passes, pixel-us, check-us),
# and what the GPU was clocked at while it ran. Read-only apart from killing the browsers, which is the point of the control.
#   tooling/native/swap-cost-probe.ps1 -Tag swap1            # browsers killed, 60 s at 120 Hz, 16 surfaces
#   tooling/native/swap-cost-probe.ps1 -Keep -Seconds 30     # leave Safari alone and measure whatever is on screen
param([string]$Board = '192.168.31.98', [int]$SshPort = 2222, [string]$Tag = 'swap', [int]$Seconds = 60, [int]$Load = 16,
      [int]$Settle = 20, [switch]$Keep)
$ErrorActionPreference = 'Continue'
Set-Location $PSScriptRoot\..\..
$KEY = Join-Path (Get-Location) 'retained\backups\usb-dev-key\dev2'
function Str($b) { ($b | ForEach-Object { "$_" }) -join ' ' }
function Board($c) { Str (& ssh -n -p $SshPort -i $KEY -o StrictHostKeyChecking=no -o UserKnownHostsFile=$env:TEMP\piano-known-hosts -o BatchMode=yes -o LogLevel=ERROR -o ConnectTimeout=12 ("root@" + $Board) $c 2>&1) }
function Snap([string]$what) { (Board ("sysctl -n " + $what)) }
function Field([string]$text, [string]$name) { $m = [regex]::Match($text, ($name + '[=:] ?(\d+)')); if ($m.Success) { return [int64]$m.Groups[1].Value } else { return $null } }
Write-Output ('board ' + $Board + ', tag ' + $Tag + ', ' + $Seconds + ' s at 120 Hz with ' + $Load + ' surfaces' + $(if ($Keep) { ', browsers left alone' } else { ', browsers killed first' }))
$before = Snap 'machdep.piano_dpu_snapshot'
Write-Output ('before: ' + ($before -replace '\s+', ' '))
if (-not $Keep) {
  Write-Output ('browsers before: ' + (Board 'pgrep -x Safari | tr "\n" " "; pgrep -f WebKit.WebContent | tr "\n" " "; echo'))
  Board 'pkill -x Safari; pkill -f WebKit.WebContent; sync' | Out-Null
  Start-Sleep -Seconds $Settle
  Write-Output ('after the kill, resting ' + $Settle + ' s, web content processes left: ' + ((Board 'pgrep -x Safari | wc -l; pgrep -f WebKit.WebContent | wc -l') -replace '\s+', ' '))
}
$gpu0 = Snap 'machdep.piano_gpu_state'
$ws0 = (Board "ps -Ao pcpu,comm | awk '/WindowServer/{print `$1; exit}'")
$probe = Board 'test -x /Users/Shared/piano-frametime && echo PROBE_PRESENT || echo PROBE_ABSENT'
if ($probe -notmatch 'PROBE_PRESENT') { Write-Output 'FAIL - /Users/Shared/piano-frametime is not on the board; stage it from out\native-tools first'; exit 2 }
$run = Board ("cd /Users/Shared; launchctl asuser 501 sudo -u piano /Users/Shared/piano-frametime --fps 120 --seconds $Seconds --load $Load >/tmp/ft-$Tag.json 2>/tmp/ft-$Tag.err; cat /tmp/ft-$Tag.err")
Write-Output ('probe: ' + ($run -replace '\s+', ' '))
$gpu1 = Snap 'machdep.piano_gpu_state'
$ws1 = (Board "ps -Ao pcpu,comm | awk '/WindowServer/{print `$1; exit}'")
$after = Snap 'machdep.piano_dpu_snapshot'
Write-Output ('gpu before: ' + (($gpu0 -replace '\s+', ' ').Substring(0, [Math]::Min(170, ($gpu0 -replace '\s+',' ').Length))))
Write-Output ('gpu after : ' + (($gpu1 -replace '\s+', ' ').Substring(0, [Math]::Min(170, ($gpu1 -replace '\s+',' ').Length))))
Write-Output ('windowserver cpu: ' + $ws0 + ' before, ' + $ws1 + ' after')
$d = [ordered]@{ tag = $Tag; at = (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'); seconds = $Seconds; load = $Load; kept = [bool]$Keep }
foreach ($k in @('shown', 'passes', 'pixel_us', 'pixel-us', 'check_us', 'check-us', 'ticks', 'swaps')) {
  $a = Field $before $k; $b = Field $after $k
  if ($null -ne $a -and $null -ne $b) { $d[$k] = ($b - $a) }
}
$ftj = Join-Path (Get-Location) ('logs\ft-' + $Tag + '.json')
(Str (& scp -P $SshPort -i $KEY -o StrictHostKeyChecking=no -o UserKnownHostsFile=$env:TEMP\piano-known-hosts -o BatchMode=yes -o LogLevel=ERROR -o ConnectTimeout=15 ("root@" + $Board + ":/tmp/ft-" + $Tag + ".json") $ftj 2>&1)) | Out-Null
$oj = $null; if (Test-Path $ftj) { try { $oj = Get-Content $ftj -Raw | ConvertFrom-Json } catch { } }
if ($oj) {
  $src = $null; $name = ''
  if ($oj.display_link_target -and $oj.display_link_target.intervals) { $src = $oj.display_link_target; $name = 'display-link target' }
  elseif ($oj.presented -and $oj.presented.intervals) { $src = $oj.presented; $name = 'drawable presentedTime' }
  if ($src) {
    $iv = @($src.intervals | Where-Object { $_ -gt 0 })
    $b1 = @($iv | Where-Object { $_ -ge 7.5 -and $_ -le 9.5 }).Count      # one vsync at 120 Hz
    $b2 = @($iv | Where-Object { $_ -gt 9.5 -and $_ -le 18.5 }).Count     # two vsyncs
    $rest = $iv.Count - $b1 - $b2
    $d.hist_from = $name; $d.one_vsync = $b1; $d.two_vsync = $b2; $d.beyond = $rest
    Write-Output ('histogram from ' + $name + ': ' + $b1 + ' at one vsync, ' + $b2 + ' at two, ' + $rest + ' beyond, of ' + $iv.Count)
    if ($b1 -gt (2 * ($b2 + $rest))) { $d.verdict = 'H3-or-healthy: mostly one vsync' }
    elseif ($b2 -gt $b1 -and $d['check-us'] -ne $null -and $d['check-us'] -lt 2000) { $d.verdict = 'H2: a two-vsync rhythm with a cheap check, so the swap completion timing is the item' }
    elseif ($b2 -gt $b1) { $d.verdict = 'H1-or-H2: a two-vsync rhythm; read the pixel-us/check-us deltas and the clock line above to tell them apart' }
    else { $d.verdict = 'broad: ' + $rest + ' of ' + $iv.Count + ' intervals off both grids, which is a throughput story (H1)' }
  } else { $d.verdict = 'the probe reported no interval array, so the histogram could not be binned' }
  if ($oj.display_link_target) { $d.cadence_hz = [math]::Round([double] $oj.display_link_target.cadence_hz, 2); $d.missed = $oj.display_link_target.missed }
} else { $d.verdict = 'the probe JSON did not come back, so nothing was binned' }
$line = ($d.GetEnumerator() | ForEach-Object { $_.Key + '=' + $_.Value }) -join ' '
Write-Output ('result: ' + $line)
($d | ConvertTo-Json -Compress) | Set-Content -LiteralPath (Join-Path (Get-Location) ('logs\swap-cost-' + $Tag + '.json')) -Encoding UTF8
exit 0
