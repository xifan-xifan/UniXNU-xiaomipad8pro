# Name the function WindowServer spends its core in while web content presents continuously.
# The reading that started this is docs/results-2026-12-02-the-desktop-composes-at-120-hz-and-only-a-saturating-windowserver-pulls-it-to-58.md:
# with a web page continuously presenting, the compositor submits at ~57.6 Hz and WindowServer holds ~99.9 % of a core, while the panel
# keeps scanning at 120 Hz. Killing the page returns the compositor to 119.42 Hz at 11.4 % CPU. That says who pays but not what for, and
# the difference between "the GPU cannot sample this surface so WindowServer blends on the CPU" and "the page asks for more frames than
# there are" is a stack, not a percentage.
# This script puts a silent animated page on the board (tooling/native/assets/piano-anim.html, a canvas that repaints every animation
# frame and makes no sound, so it is usable during the owner's quiet hours), samples WindowServer for the same window that
# piano-frametime measures cadence in, and prints the heaviest branch of the sample. Cadence and WindowServer CPU are reported around
# the window so a fix can be graded against the same two numbers.
#   tooling/native/windowserver-hotpath.ps1 -Tag wsh1                 # stage the silent page, sample 20 s
#   tooling/native/windowserver-hotpath.ps1 -Keep -Seconds 30         # sample whatever is on screen now (a real page, muted by hand)
#   tooling/native/windowserver-hotpath.ps1 -Url https://example.com  # open that URL instead of the staged page
param([string]$Board = '192.168.31.98', [int]$SshPort = 2222, [string]$Tag = 'wsh', [int]$Seconds = 20,
      [int]$Load = 16, [int]$Settle = 12, [string]$Url = '', [switch]$Keep)
$ErrorActionPreference = 'Continue'
Set-Location $PSScriptRoot\..\..
$KEY = Join-Path (Get-Location) 'retained\backups\usb-dev-key\dev2'
$KHS = "-oUserKnownHostsFile=" + $env:TEMP + "\piano-known-hosts"
function Str($b) { ($b | ForEach-Object { "$_" }) -join ' ' }
function Board($c) { Str (& ssh -n -p $SshPort -i $KEY -o StrictHostKeyChecking=no $KHS -o BatchMode=yes -o LogLevel=ERROR -o ConnectTimeout=12 ("root@" + $Board) $c 2>&1) }
function Snap([string]$what) { (Board ("sysctl -n " + $what)) }
function WSCpu { (Board "ps -Ao pcpu,comm | awk '/WindowServer/{print `$1; exit}'") }
function Trim200([string]$s) { $s = $s -replace '\s+', ' '; if ($s.Length -gt 200) { $s.Substring(0, 200) } else { $s } }
$page = '/Users/Shared/piano-anim.html'
Write-Output ('board ' + $Board + ' tag ' + $Tag + ': sampling WindowServer for ' + $Seconds + ' s while a page presents continuously')
if (-not $Keep) {
  if ($Url) {
    Write-Output ('opening the given URL: ' + (Board ('launchctl asuser 501 sudo -u piano open -a Safari "' + $Url + '"')) -replace '\s+', ' ')
  } else {
    $local = Join-Path $PSScriptRoot 'assets\piano-anim.html'
    & scp -P $SshPort -i $KEY -o StrictHostKeyChecking=no $KHS -o BatchMode=yes -o LogLevel=ERROR -o ConnectTimeout=15 $local ("root@" + $Board + ":" + $page) 2>&1 | Out-Null
    Write-Output ('staged ' + $page + ': ' + ((Board ("wc -c " + $page)) -replace '\s+', ' '))
    Write-Output ('opening the staged page: ' + (Board ('launchctl asuser 501 sudo -u piano open -a Safari file://' + $page)) -replace '\s+', ' ')
  }
  Start-Sleep -Seconds $Settle
}
Write-Output ('web content processes: ' + ((Board 'pgrep -f WebKit.WebContent | wc -l') -replace '\s+', ' ') + '; WindowServer CPU before: ' + (WSCpu) + ' %')
$d0 = Snap 'machdep.piano_dpu_snapshot'
$g0 = Snap 'machdep.piano_gpu_state'
$probe = Board 'test -x /Users/Shared/piano-frametime && echo PROBE_PRESENT || echo PROBE_ABSENT'
if ($probe -match 'PROBE_PRESENT') {
  $probeRun = [Math]::Max(60, $Seconds + 6)   # the probe refuses --seconds below 60; a shorter value exits on its usage text and leaves a 0-byte json
  $remote = "launchctl asuser 501 sudo -u piano /Users/Shared/piano-frametime --fps 120 --seconds $probeRun --load $Load >/tmp/ft-$Tag.json 2>/tmp/ft-$Tag.err; echo probe_exit=$? >/tmp/ft-$Tag.exit"
  Start-Process -FilePath ssh -ArgumentList @('-n','-p',"$SshPort",'-i',$KEY,'-o','StrictHostKeyChecking=no',$KHS,'-o','BatchMode=yes','-o','LogLevel=ERROR',("root@" + $Board), $remote) -WindowStyle Hidden | Out-Null
}
  $lat0 = 0; if ($d0 -match 'clean: shown (\d+)') { $lat0 = [int64] $Matches[1] }
$clock = [diagnostics.stopwatch]::StartNew()
$sampled = Board ("sample WindowServer $Seconds -f /tmp/ws-$Tag.txt >/tmp/ws-$Tag.log 2>&1; wc -l /tmp/ws-$Tag.txt")
if ($probeRun -gt $Seconds) { Start-Sleep -Seconds ($probeRun - $Seconds + 3) }   # the probe writes its json when it exits
Write-Output ('sample: ' + ($sampled -replace '\s+', ' '))
Write-Output ('WindowServer CPU after: ' + (WSCpu) + ' %')
Write-Output ('dpu before: ' + (Trim200 $d0))
$d1 = Snap 'machdep.piano_dpu_snapshot'
Write-Output ('dpu after : ' + (Trim200 $d1))
  if ($d1 -match 'clean: shown (\d+)') { $elapsed = $clock.Elapsed.TotalSeconds; Write-Output ('glass shown ' + ([int64] $Matches[1] - $lat0) + ' presentations in ' + [math]::Round($elapsed,1) + ' s = ' + [math]::Round(([int64] $Matches[1] - $lat0) / $elapsed, 2) + ' presented Hz') }
Write-Output ('gpu before: ' + (Trim200 $g0))
Write-Output ('gpu after : ' + (Trim200 (Snap 'machdep.piano_gpu_state')))
$dir = Join-Path (Get-Location) 'logs\ws-samples'
New-Item -ItemType Directory -Force -Path $dir | Out-Null
Write-Output ('probe exit: ' + ((Board "cat /tmp/ft-$Tag.exit 2>/dev/null") -replace '\s+', ' '))
foreach ($f in @("/tmp/ws-$Tag.txt", "/tmp/ft-$Tag.json", "/tmp/ft-$Tag.err")) {
  & scp -P $SshPort -i $KEY -o StrictHostKeyChecking=no $KHS -o BatchMode=yes -o LogLevel=ERROR -o ConnectTimeout=15 ("root@" + $Board + ":" + $f) (Join-Path $dir (Split-Path $f -Leaf)) 2>&1 | Out-Null
}
$txt = Join-Path $dir ("ws-" + $Tag + ".txt")
if (Test-Path $txt) {
  Write-Output ('--- heaviest frames of ' + (Split-Path $txt -Leaf) + ' (count leaf-path) ---')
  $lines = Get-Content $txt
  $printed = 0
  foreach ($ln in $lines) {
    if ($ln -match '^\s+\d+\s+\S') { Write-Output $ln.TrimEnd(); $printed++ }
    if ($printed -ge 24) { break }
  }
  Write-Output ('sample file: ' + $txt + ' (' + $lines.Count + ' lines)')
} else {
  Write-Output ('FAIL - no sample came back; the board said: ' + ($sampled -replace '\s+', ' '))
}
$fterr = Join-Path $dir ("ft-" + $Tag + ".err")
if ((Test-Path $fterr) -and ((Get-Item $fterr).Length -gt 0)) {
  Write-Output '--- probe census (the plugin record kept in the animating process) ---'
  Get-Content $fterr | Select-String -Pattern 'ws-oom2' | Select-Object -Last 3 | ForEach-Object { Write-Output $_.Line.Trim() }
}
$ftj = Join-Path $dir ("ft-" + $Tag + ".json")
if ((Test-Path $ftj) -and ((Get-Item $ftj).Length -eq 0)) { Remove-Item $ftj }
if (Test-Path $ftj) {
  try {
    $oj = Get-Content $ftj -Raw | ConvertFrom-Json
    if ($oj.display_link_target) {
      Write-Output ('cadence in the same window: ' + [math]::Round([double] $oj.display_link_target.cadence_hz, 2) + ' Hz over ' + $oj.display_link_target.intervals + ' intervals, p50 ' + [math]::Round([double] $oj.display_link_target.p50_ms, 2) + ' ms, missed vsyncs ' + $oj.display_link_target.missed_vsync)
    }
  } catch { Write-Output ('cadence json unreadable: ' + $_.Exception.Message) }
}
