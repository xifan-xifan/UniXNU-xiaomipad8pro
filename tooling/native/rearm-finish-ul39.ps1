# Keep the ul39 chain armed until the tablet answers, so that plugging the cable back in at any hour still finishes the
# acceptance instead of waiting for someone to relaunch the chain by hand. One process, one decision per poll:
#
#   tooling/native/rearm-finish-ul39.ps1 [-MaxHours 20] [-PollMinutes 5] [-Board 192.168.31.98]
#
# Nothing here touches the tablet beyond `fastboot devices` / `adb devices` / a ping, all read-only. When the chain has given
# up (finish-ul39.ps1 exits after -GiveUpMinutes) and the tablet is still silent, the chain starts again with the same
# arguments; the audio leg inside it keeps its own 09:00-22:00 guard (tooling/native/daily-checks.ps1), so a re-arm in the
# middle of the night stays silent.
param([int]$MaxHours = 20, [int]$PollMinutes = 5, [string]$Board = '192.168.31.98', [int]$SshPort = 2222)
$D = Split-Path -Parent (Split-Path -Parent $PSCommandPath)
$D = Split-Path -Parent $D
$Log = Join-Path $D 'logs\finish-ul39-rearm.log'
function L($m) { $line = ((Get-Date).ToString('HH:mm:ss')) + ' ' + $m; Add-Content -Path $Log -Value $line; Write-Output $line }
function Chain-Running {
  # Ask the lock the chain takes at startup instead of scanning process names: this watcher's own command line contains the
  # chain script's name, and the scan twice reported a chain that was alive as gone (14:49:05 and 14:54:43 on 2026-11-30).
  # A lock that cannot be inspected counts as held, so the watcher never starts a second chain.
  try { $m = [System.Threading.Mutex]::OpenExisting('Local\piano-finish-ul39-chain'); $m.Dispose(); return $true }
  catch [System.Threading.WaitHandleCannotBeOpenedException] { return $false }
  catch { return $true }
}
function Board-Visible {
  if ((fastboot devices 2>$null | Where-Object { $_ -match '\S' })) { return 'fastboot' }
  if ((adb devices 2>$null | Select-Object -Skip 1 | Where-Object { $_ -match "`tdevice" })) { return 'adb' }
  if (Test-Connection -ComputerName $Board -Count 1 -Quiet -ErrorAction SilentlyContinue) { return 'ping' }
  if ((Test-NetConnection -ComputerName $Board -Port $SshPort -WarningAction SilentlyContinue -ErrorAction SilentlyContinue).TcpTestSucceeded) { return 'ssh' }
  return ''
}
L ('=== re-arm watcher start (max ' + $MaxHours + ' h, poll ' + $PollMinutes + ' min) ===')
$end = (Get-Date).AddHours($MaxHours)
while ((Get-Date) -lt $end) {
  $seen = Board-Visible
  if ($seen) { L ('board answers on ' + $seen + '; the chain no longer needs a re-arm'); exit 0 }
  if (-not (Chain-Running)) {
    L 'chain is not running and the tablet is silent; starting finish-ul39 again'
    Start-Process -WindowStyle Hidden -FilePath 'powershell.exe' -ArgumentList @('-NoProfile', '-ExecutionPolicy', 'Bypass',
      '-File', (Join-Path $D 'tooling\native\finish-ul39.ps1'), '-WaitMinutes', '600', '-GiveUpMinutes', '600', '-Audio')
  }
  Start-Sleep -Seconds ([Math]::Max(60, $PollMinutes * 60))
}
L 'watcher budget over, chain not confirmed; nothing was written to the tablet'
exit 1
