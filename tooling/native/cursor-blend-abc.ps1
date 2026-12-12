# Three-arm cursor blend over the dock. ul258 defaults to the plane own alpha, so A is that default, B is the stage
# constant every boot up to ul257 shipped, and C is the default with the C3 triple programmed like the colour one.
# programmed like C0. Prints a boundary line per arm so a spoken verdict maps to a number.
#   tooling/native/cursor-blend-abc.ps1 [-Cycles 3] [-HoldSec 15]
param([string]$Board = '', [int]$SshPort = 2222, [int]$Cycles = 3, [int]$HoldSec = 15,
      [double]$DockY = 1005, [double]$DockX0 = 360, [double]$DockX1 = 1225)
$ErrorActionPreference = 'Continue'
Set-Location (Join-Path $PSScriptRoot '..\..')
$KEY = 'retained\backups\usb-dev-key\dev2'
if (-not $Board) { $Board = (((& powershell -NoProfile -ExecutionPolicy Bypass -File tooling\native\board-address.ps1) -join '') -split ' ')[0] }
$SSHOpts = @('-n', '-p', "$SshPort", '-i', $KEY, '-o', 'StrictHostKeyChecking=no', "-oUserKnownHostsFile=$env:TEMP\piano-known-hosts",
             '-o', 'BatchMode=yes', '-o', 'LogLevel=ERROR', '-o', 'ConnectTimeout=8', "root@$Board")
function Board([string]$c) { (((& ssh @SSHOpts $c 2>&1) | ForEach-Object { "$_" }) -join ' ') -replace "`r", '' }
$GUI = 'launchctl asuser 501 sudo -u piano '
$hover = $GUI + '/Users/Shared/piano-pointer hover ' + $DockX0 + ' ' + $DockY + ' ' + $DockX1 + ' ' + $DockY + ' 45 22 4000'
$loop = Start-Process -FilePath ssh -ArgumentList ($SSHOpts + @($hover + ' >/dev/null 2>&1')) -WindowStyle Hidden -PassThru
Write-Output ('=== ABC board ' + $Board + ' cycles ' + $Cycles + ' hold ' + $HoldSec + 's ' + (Get-Date -Format HH:mm:ss))
try {
  for ($c = 1; $c -le $Cycles; $c++) {
    foreach ($arm in @(@('A', 0), @('B', 1024), @('C', 128))) {
      Board ('sysctl -w machdep.native_gop_cursor_probe=' + $arm[1]) | Out-Null
      Write-Output ((Get-Date -Format HH:mm:ss) + '  arm ' + $arm[0] + ' (probe ' + $arm[1] + ')')
      Start-Sleep -Seconds $HoldSec
    }
  }
} finally {
  Board 'sysctl -w machdep.native_gop_cursor_probe=0' | Out-Null
  Stop-Process -Id $loop.Id -Force -ErrorAction SilentlyContinue
  Write-Output ((Get-Date -Format HH:mm:ss) + '  done, probe back to 0')
}
