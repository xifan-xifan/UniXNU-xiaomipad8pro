# One line saying what this host can see of the tablet at this instant: ABL fastboot, adb, the serial port, the board address.
# Read-only, and meant to be appended to a leg log the moment a leg fails: "boot_completed empty" cannot tell a slow Android
# from a bench that lost the cable, and on 2026-11-30 09:57 the two looked identical, which cost the rest of that suite.
#   tooling/native/host-view.ps1 [-Fastboot PATH] [-Adb PATH] [-Port COM5] [-Board 192.168.31.98] [-SshPort 2222]
param([string]$Fastboot = 'fastboot', [string]$Adb = 'adb', [string]$Port = 'COM5', [string]$Board = '192.168.31.98', [int]$SshPort = 2222)
function Flat([string]$s) { return ($s -replace '\s+', ' ').Trim() }
$Repo = Split-Path -Parent (Split-Path -Parent $PSCommandPath)
function Tool([string]$name, [string]$given) {
  # The legs keep their own platform-tools copy under out/, which is not on PATH and not in git; a bare name therefore has to
  # try PATH and then that copy before the line says the tool is absent.
  if ((Test-Path $given) -or (Get-Command $given -ErrorAction SilentlyContinue)) { return $given }
  $local = Join-Path $Repo ('out\pt33\platform-tools\' + $name)
  if (Test-Path $local) { return $local }
  return ''
}
function List($exe, $verb) {
  if (-not $exe) { return 'tool absent' }
  try { return (Flat ((& $exe $verb 2>&1 | Out-String))) } catch { return 'tool failed' }
}
$fb = List (Tool 'fastboot.exe' $Fastboot) 'devices'
$ab = List (Tool 'adb.exe' $Adb) 'devices'
$ports = [System.IO.Ports.SerialPort]::GetPortNames()
$ports = if ($ports) { ($ports | Sort-Object) -join ',' } else { 'none' }
$open = if ($ports -split ',' | Where-Object { $_ -eq $Port }) { 'open' } else { 'absent' }
$reply = if (Test-Connection -ComputerName $Board -Count 1 -Quiet -ErrorAction SilentlyContinue) { 'ping up' } else { 'no ping' }
$ssh = (Test-NetConnection -ComputerName $Board -Port $SshPort -WarningAction SilentlyContinue -ErrorAction SilentlyContinue).TcpTestSucceeded
$sshText = if ($ssh) { 'ssh open' } else { 'ssh closed' }
Write-Output ('host sees: fastboot [' + $fb + '] adb [' + $ab + '] serial ' + $Port + ' ' + $open + ' (ports ' + $ports + ') board ' +
  $Board + ' ' + $reply + ' ' + $sshText)
