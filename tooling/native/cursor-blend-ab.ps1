# Alternate the cursor plane's blend between the stage constant (the shipped 0) and the glyph's own pixels' alpha (512) for as
# long as somebody can look at the panel, and log the boundaries. The two states differ by a 128x128 opaque quad versus an arrow
# shape, so anyone who walks past can say which half of the cycle looked right; the log turns their sentence into a decision.
#   tooling/native/cursor-blend-ab.ps1 [-Rounds 15] [-HoldSec 20]
param([string]$Board = '', [int]$SshPort = 2222, [int]$Rounds = 15, [int]$HoldSec = 20,
      [double]$DockY = 1005, [double]$DockX0 = 360, [double]$DockX1 = 1225)
$ErrorActionPreference = 'Continue'
Set-Location (Join-Path $PSScriptRoot '..\..')
$KEY = 'retained\backups\usb-dev-key\dev2'
if (-not $Board) { $Board = (((& powershell -NoProfile -ExecutionPolicy Bypass -File tooling\native\board-address.ps1) -join '') -split ' ')[0] }
Write-Output ('=== blend A/B board ' + $Board + ' rounds ' + $Rounds + ' hold ' + $HoldSec + 's ' + (Get-Date -Format HH:mm:ss))
$SSHOpts = @('-n', '-p', "$SshPort", '-i', $KEY, '-o', 'StrictHostKeyChecking=no', "-oUserKnownHostsFile=$env:TEMP\piano-known-hosts",
             '-o', 'BatchMode=yes', '-o', 'LogLevel=ERROR', '-o', 'ConnectTimeout=8', "root@$Board")
$GUI = 'launchctl asuser 501 sudo -u piano '
function Board([string]$c) { (((& ssh @SSHOpts $c 2>&1) | ForEach-Object { "$_" }) -join ' ') -replace "`r", '' }
$hover = $GUI + '/Users/Shared/piano-pointer hover ' + $DockX0 + ' ' + $DockY + ' ' + $DockX1 + ' ' + $DockY + ' 45 22 4000'
$loop = Start-Process -FilePath ssh -ArgumentList ($SSHOpts + @($hover + ' >/dev/null 2>&1')) -WindowStyle Hidden -PassThru
try {
  for ($r = 1; $r -le $Rounds; $r++) {
    foreach ($v in @(0, 512)) {
      Board ('sysctl -w machdep.native_gop_cursor_probe=' + $v) | Out-Null
      Write-Output ((Get-Date -Format HH:mm:ss) + '  ' + $(if ($v) { 'B: the glyph''s own alpha (512)' } else { 'A: the shipped constant alpha (0)' }))
      Start-Sleep -Seconds $HoldSec
    }
  }
} finally {
  Board 'sysctl -w machdep.native_gop_cursor_probe=0' | Out-Null
  Stop-Process -Id $loop.Id -Force -ErrorAction SilentlyContinue
  Write-Output ((Get-Date -Format HH:mm:ss) + '  done, probe back to 0')
}
