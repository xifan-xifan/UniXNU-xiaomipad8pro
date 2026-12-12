# Read the cursor-plane candidates off the glass. The dock keeps animating under the pointer for the whole run (a hover loop
# the board drives itself), so a fix shows up as the garbling vanishing while the pointer is still moving, and the operator
# only has to say which stop changed it. Each stop writes machdep.native_gop_cursor_probe and holds it long enough to judge.
#
#   tooling/native/cursor-probe-glass-sweep.ps1 [-Values 64,1,8,65,32] [-HoldSec 25]
param([string]$Board = '', [int]$SshPort = 2222, [string]$Values = '64,1,8,65,32', [int]$HoldSec = 25,
      [double]$DockY = 1005, [double]$DockX0 = 360, [double]$DockX1 = 1225)
$ErrorActionPreference = 'Continue'
Set-Location (Join-Path $PSScriptRoot '..\..')
$KEY = 'retained\backups\usb-dev-key\dev2'
if (-not $Board) {
  $Board = (((& powershell -NoProfile -ExecutionPolicy Bypass -File tooling\native\board-address.ps1) -join '') -split ' ')[0]
}
Write-Output ("=== glass sweep $Board stops " + $Values + " hold " + $HoldSec + "s " + (Get-Date -Format HH:mm:ss))
$SSHOpts = @('-n', '-p', "$SshPort", '-i', $KEY, '-o', 'StrictHostKeyChecking=no',
             "-oUserKnownHostsFile=$env:TEMP\piano-known-hosts", '-o', 'BatchMode=yes', '-o', 'LogLevel=ERROR',
             '-o', 'ConnectTimeout=8', "root@$Board")
$GUI = 'launchctl asuser 501 sudo -u piano '
function Board([string]$c) { (((& ssh @SSHOpts $c 2>&1) | ForEach-Object { "$_" }) -join ' ') -replace "`r", '' }
$hover = $GUI + '/Users/Shared/piano-pointer hover ' + $DockX0 + ' ' + $DockY + ' ' + $DockX1 + ' ' + $DockY + ' 45 22 200'
$loop = Start-Process -FilePath ssh -ArgumentList ($SSHOpts + @($hover + ' >/dev/null 2>&1')) -WindowStyle Hidden -PassThru
try {
  foreach ($v in ($Values -split ',')) {
    $v = $v.Trim()
    Board ('sysctl -w machdep.native_gop_cursor_probe=' + $v) | Out-Null
    Write-Output ((Get-Date -Format HH:mm:ss) + '  stop probe=' + $v)
    Start-Sleep -Seconds $HoldSec
    Write-Output ('        ' + (Board 'sysctl -n machdep.native_gop_cursor' | ForEach-Object { $_ -replace '.*glyph', 'glyph' }))
  }
} finally {
  Board 'sysctl -w machdep.native_gop_cursor_probe=0' | Out-Null
  Stop-Process -Id $loop.Id -Force -ErrorAction SilentlyContinue
  Write-Output ((Get-Date -Format HH:mm:ss) + '  done, probe back to 0')
}
