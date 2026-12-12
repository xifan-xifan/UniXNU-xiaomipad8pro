# Does the panel keep a pointer trail after the pointer has gone? The owner's photo shows several cursor glyphs left
# behind, while a screencapture of WindowServer's own composition at the same moment is clean, so the question is which
# layer is keeping them. This probe answers it from the panel's own scanout with no eyes on the glass: stills of a still
# desktop, a pointer sweep across the wallpaper, stills again once the pointer has stopped, and the diffs between them.
# A correct panel differs at the pointer's resting position only; a panel that keeps the glyph differs along the path.
#
# -Plane adds the differential the stills cannot settle: the same resting state shot again with the DPU's own cursor
# stage switched off (machdep.native-gop-display-cursor-plane=0, software composition) and then back on.
#
#   tooling/native/cursor-ghost-probe.ps1 [-Tag gh1] [-SweepSec 6] [-SweepHz 60] [-Plane] [-Drags 0]
param([string]$Board = '', [int]$SshPort = 2222, [string]$Tag = 'ghost', [int]$SweepSec = 6, [int]$SweepHz = 60,
      [switch]$Plane, [int]$Drags = 0)
$ErrorActionPreference = 'Continue'
Set-Location (Join-Path $PSScriptRoot '..\..')
$KEY = 'retained\backups\usb-dev-key\dev2'
$dir = "logs\shots-$Tag"
New-Item -ItemType Directory -Force $dir | Out-Null
if (-not $Board) {
  $Board = (((& powershell -NoProfile -ExecutionPolicy Bypass -File tooling\native\board-address.ps1) -join '') -split ' ')[0]
}
Write-Output ("=== cursor-ghost-probe $Tag board $Board " + (Get-Date -Format HH:mm:ss))
$SSHOpts = @('-n', '-p', "$SshPort", '-i', $KEY, '-o', 'StrictHostKeyChecking=no',
             "-oUserKnownHostsFile=$env:TEMP\piano-known-hosts", '-o', 'BatchMode=yes', '-o', 'LogLevel=ERROR',
             '-o', 'ConnectTimeout=8', "root@$Board")
$GUI = 'launchctl asuser 501 sudo -u piano '
function Board([string]$c) { (((& ssh @SSHOpts $c 2>&1) | ForEach-Object { "$_" }) -join ' ') -replace "`r", '' }
function Shot([string]$name) {
  $local = Join-Path $dir $name
  for ($t = 1; $t -le 4; $t++) {
    $r = Board ('/Users/Shared/gop-shot /Users/Shared/' + $name)
    [void](& scp -P $SshPort -i $KEY -o StrictHostKeyChecking=no "-oUserKnownHostsFile=$env:TEMP\piano-known-hosts" -o BatchMode=yes -o LogLevel=ERROR ("root@" + $Board + ":/Users/Shared/" + $name) $local 2>&1)
    if ((Test-Path $local) -and ((Get-Item $local).Length -gt 100000)) { return (Get-Item $local).Length }
    if ($t -eq 1) { Write-Output ('  shot ' + $name + ' refused: ' + $r.Substring(0, [Math]::Min(150, $r.Length))) }
    Start-Sleep -Milliseconds 900
  }
  return 0
}
function Diff([string]$x, [string]$y) {
  ((& powershell -NoProfile -ExecutionPolicy Bypass -File tooling\native\panel-shot-diff.ps1 -A $x -B $y) -join '')
}
Write-Output ('before: ' + (Board 'sysctl -n machdep.native_gop_cursor'))
$h0 = Shot 'h0.png'
$h1 = Shot 'h1.png'
Write-Output ('idle h0=' + $h0 + ' B h1=' + $h1 + ' B: ' + $(if ($h0 -and $h1) { Diff "$dir\h0.png" "$dir\h1.png" } else { 'no pair' }))
Write-Output ('pointer before: ' + (Board ($GUI + '/Users/Shared/piano-pointer 2>&1 | tail -1')))
$sweep = Start-Process -FilePath ssh -ArgumentList ($SSHOpts + @($GUI + '/Users/Shared/piano-pointer sweep ' + $SweepSec + ' ' + $SweepHz)) -WindowStyle Hidden -RedirectStandardOutput "logs\$Tag-sweep.out" -PassThru
Wait-Process -Id $sweep.Id -Timeout ($SweepSec + 40) -ErrorAction SilentlyContinue
Write-Output ('sweep: ' + (((Get-Content "logs\$Tag-sweep.out" -ErrorAction SilentlyContinue) -join ' ') -replace '\s+', ' '))
if ($Drags -gt 0) {
  $loop = 'for i in $(seq 1 ' + $Drags + '); do ' + $GUI + '/Users/Shared/piano-pointer drag 400 500 1100 500 60 16 >/dev/null 2>&1; done; echo drags done'
  $d = Start-Process -FilePath ssh -ArgumentList ($SSHOpts + @($loop)) -WindowStyle Hidden -PassThru
  Wait-Process -Id $d.Id -Timeout 150 -ErrorAction SilentlyContinue
  Write-Output ('drags: ' + $Drags)
}
Start-Sleep -Seconds 3
$h2 = Shot 'h2.png'
Write-Output ('after sweep h2=' + $h2 + ' B: ' + $(if ($h1 -and $h2) { Diff "$dir\h1.png" "$dir\h2.png" } else { 'no pair' }))
Start-Sleep -Seconds 2
$h3 = Shot 'h3.png'
Write-Output ('still again h3=' + $h3 + ' B: ' + $(if ($h2 -and $h3) { Diff "$dir\h2.png" "$dir\h3.png" } else { 'no pair' }))
Write-Output ('pointer after: ' + (Board ($GUI + '/Users/Shared/piano-pointer 2>&1 | tail -1')))
if ($Plane) {
  Write-Output ('plane off -> ' + (Board 'sysctl machdep.native-gop-display-cursor-plane=0'))
  Start-Sleep -Seconds 2
  $h4 = Shot 'h4.png'
  Write-Output ('plane off h4=' + $h4 + ' B: ' + $(if ($h2 -and $h4) { Diff "$dir\h2.png" "$dir\h4.png" } else { 'no pair' }))
  Write-Output ('plane on -> ' + (Board 'sysctl machdep.native-gop-display-cursor-plane=1'))
  Start-Sleep -Seconds 2
  $h5 = Shot 'h5.png'
  Write-Output ('plane on h5=' + $h5 + ' B: ' + $(if ($h4 -and $h5) { Diff "$dir\h4.png" "$dir\h5.png" } else { 'no pair' }))
}
Write-Output ('after: ' + (Board 'sysctl -n machdep.native_gop_cursor'))
Write-Output ('stills in ' + $dir)
