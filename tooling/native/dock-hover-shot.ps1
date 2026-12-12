# Is a garbled dock icon under the pointer born in the composition or only on the glass? Park the pointer clear of the
# dock and shoot the scan-out; slide it along the dock row and shoot again once magnification has settled; park and shoot a
# third time. Diffs inside the dock band mean WindowServer itself composes different icon pixels while the pointer is on the
# dock, which is upstream of the DPU cursor plane and invisible to it. A clean set means the garbling is the plane's own read.
#
#   tooling/native/dock-hover-shot.ps1 [-Tag dock1] [-SettleSec 3] [-DockY 2010]
param([string]$Board = '', [int]$SshPort = 2222, [string]$Tag = 'dock1', [int]$SettleSec = 3,
      [double]$AwayX = 420, [double]$AwayY = 330, [double]$DockY = 2010, [double]$DockX0 = 700, [double]$DockX1 = 2450)
$ErrorActionPreference = 'Continue'
Set-Location (Join-Path $PSScriptRoot '..\..')
$KEY = 'retained\backups\usb-dev-key\dev2'
$dir = "logs\shots-$Tag"
New-Item -ItemType Directory -Force $dir | Out-Null
if (-not $Board) {
  $Board = (((& powershell -NoProfile -ExecutionPolicy Bypass -File tooling\native\board-address.ps1) -join '') -split ' ')[0]
}
Write-Output ("=== dock-hover-shot $Tag board $Board " + (Get-Date -Format HH:mm:ss))
$SSHOpts = @('-n', '-p', "$SshPort", '-i', $KEY, '-o', 'StrictHostKeyChecking=no',
             "-oUserKnownHostsFile=$env:TEMP\piano-known-hosts", '-o', 'BatchMode=yes', '-o', 'LogLevel=ERROR',
             '-o', 'ConnectTimeout=8', "root@$Board")
$GUI = 'launchctl asuser 501 sudo -u piano '
function Board([string]$c) { (((& ssh @SSHOpts $c 2>&1) | ForEach-Object { "$_" }) -join ' ') -replace "`r", '' }
function Shot([string]$name) {
  $local = Join-Path $dir $name
  for ($t = 1; $t -le 5; $t++) {
    $r = Board ('/Users/Shared/gop-shot /Users/Shared/' + $name)
    [void](& scp -P $SshPort -i $KEY -o StrictHostKeyChecking=no "-oUserKnownHostsFile=$env:TEMP\piano-known-hosts" -o BatchMode=yes -o LogLevel=ERROR ("root@" + $Board + ":/Users/Shared/" + $name) $local 2>&1)
    if ((Test-Path $local) -and ((Get-Item $local).Length -gt 100000)) { return (Get-Item $local).Length }
    if ($t -eq 1) { Write-Output ('  shot ' + $name + ' refused: ' + $r.Substring(0, [Math]::Min(120, $r.Length))) }
    Start-Sleep -Milliseconds 900
  }
  return 0
}
function Diff([string]$x, [string]$y) {
  ((& powershell -NoProfile -ExecutionPolicy Bypass -File tooling\native\panel-shot-diff.ps1 -A $x -B $y) -join '')
}
function Park([double]$x, [double]$y) { Board ($GUI + '/Users/Shared/piano-pointer hover ' + $x + ' ' + $y + ' ' + $x + ' ' + $y + ' 1 1 1 2>&1 | tail -1') }
Write-Output ('cursor: ' + (Board 'sysctl -n machdep.native_gop_cursor'))
Park $AwayX $AwayY | Out-Null
Start-Sleep -Seconds 2
$na = Shot 'a-away.png'
Park $DockX0 $DockY | Out-Null
$slide = Board ($GUI + '/Users/Shared/piano-pointer hover ' + $DockX0 + ' ' + $DockY + ' ' + $DockX1 + ' ' + $DockY + ' 60 20 2 2>&1 | tail -1')
Write-Output ('slide: ' + $slide)
Start-Sleep -Seconds $SettleSec
$nb = Shot 'b-dock.png'
Park $AwayX $AwayY | Out-Null
Start-Sleep -Seconds 2
$nc = Shot 'c-away.png'
Write-Output ('stills a=' + $na + ' b=' + $nb + ' c=' + $nc)
Write-Output ('away-vs-dock a/b: ' + $(if ($na -and $nb) { Diff "$dir\a-away.png" "$dir\b-dock.png" } else { 'no pair' }))
Write-Output ('dock-vs-away b/c: ' + $(if ($nb -and $nc) { Diff "$dir\b-dock.png" "$dir\c-away.png" } else { 'no pair' }))
Write-Output ('away-vs-away a/c: ' + $(if ($na -and $nc) { Diff "$dir\a-away.png" "$dir\c-away.png" } else { 'no pair' }))
Write-Output ('cursor: ' + (Board 'sysctl -n machdep.native_gop_cursor'))
Write-Output ('stills in ' + $dir)
