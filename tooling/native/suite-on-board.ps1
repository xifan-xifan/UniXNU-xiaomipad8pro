# The suite begins the second the board answers, so a round that needs one press on the power button never needs a person
# afterwards. Wait for ssh on the installed set, say what the boot looks like, then hand the rest to
# tooling/native/overnight-suite.ps1. A fastboot arrival instead of an ssh answer means the write did not take or the board is
# being held in ABL, so this says that and stops instead of poking a board that cannot answer. It touches nothing itself.
#   tooling/native/suite-on-board.ps1 -Prefix ul120 [-WaitMinutes 180] [-Legs all] [-ColdModes detached,console,abl]
param([Parameter(Mandatory=$true)][string]$Prefix, [string]$Board = '', [int]$SshPort = 2222, [int]$WaitMinutes = 180,
      [string]$Legs = 'all', [string]$ColdModes = '', [string]$HardReset = 'yes',
      [string]$ImageLeaf = '')   # the staged ESP the board is running, forwarded so a park can be ended by the driver's own watchdog
$ErrorActionPreference = 'Continue'
$D = Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
Set-Location $D
$PS = 'C:\WINDOWS\System32\WindowsPowerShell\v1.0\powershell.exe'
$KEY = Join-Path $D 'retained\backups\usb-dev-key\dev2'
$UKH = Join-Path $env:TEMP 'piano-known-hosts'
$F = Join-Path $D 'out\pt33\platform-tools\fastboot.exe'
$find = Join-Path $D 'tooling\native\find-tablet.py'
$log = Join-Path $D ('logs\' + $Prefix + '-waitboard.log')
function L([string]$m) { $line = (Get-Date -Format 'MM-dd HH:mm:ss') + ' | ' + $m; Add-Content -Path $log -Value $line; $line }
function FindBoard {
  if ($Board) { return $Board }
  for ($i = 1; $i -le 4; $i++) {
    $seen = ((& D:\python3\python.exe $find 2>$null) | Out-String).Trim()
    if ($seen) { return (($seen -split "`r?`n")[0]).Trim() }
    Start-Sleep -Seconds 8
  }
  return ''
}
L ('waiting up to ' + $WaitMinutes + ' min for ssh on port ' + $SshPort + ', then the ' + $Legs + ' legs')
$until = (Get-Date).AddMinutes($WaitMinutes)
$addr = ''
$said = ''
while ((Get-Date) -lt $until) {
  $fw = ((& $F devices 2>&1) | Out-String)
  if ($fw -match 'fastboot') { L ('the unit is in fastboot rather than in macOS: ' + ($fw -replace '\s+', ' ')); exit 4 }
  $addr = FindBoard
  if ($addr) {
    $said = ((& ssh -n -p $SshPort -i $KEY -o StrictHostKeyChecking=no -o UserKnownHostsFile=$UKH -o BatchMode=yes -o LogLevel=ERROR -o ConnectTimeout=8 ('root@' + $addr) 'uptime' 2>&1) | Out-String)
    if ($said -match 'load averages|up [0-9 ]*\(up') { break }
  }
  Start-Sleep -Seconds 20
}
if ($said -notmatch 'load averages|up [0-9 ]*\(up') { L 'no ssh answer inside the wait, so nothing was run'; exit 3 }
L ('the board answered from ' + $addr + ': ' + ($said -replace '\s+', ' '))
$argv_ = @('-Prefix', $Prefix, '-Note', $Prefix, '-Legs', $Legs, '-HardReset', $HardReset, '-SshPort', "$SshPort", '-Board', $addr)
if ($ColdModes) { $argv_ += @('-ColdModes', $ColdModes) }
if ($ImageLeaf) { $argv_ += @('-ImageLeaf', $ImageLeaf) }
L ('suite args: ' + ($argv_ -join ' '))
& $PS -NoProfile -ExecutionPolicy Bypass -File (Join-Path $D 'tooling\native\overnight-suite.ps1') @argv_ 2>&1 |
  ForEach-Object { Add-Content -Path $log -Value ('    ' + (($_ -replace '\s+', ' '))) }
L ('suite exit=' + $LASTEXITCODE)
exit $LASTEXITCODE
