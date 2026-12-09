# This Windows machine cannot reach the tablet's sshd directly any more: TCP to 192.168.31.98:2222 times out even with
# ssh -b bound to the WLAN address, while the same connect from mac-lan answers at once. aTrust's virtual NIC
# (10.171.x.x) is the only new route since the rounds that reached the board by address (ul195's daily pass reached
# 192.168.31.98 with https=200), and it captures the on-link traffic before the WLAN interface sees it.
# Rather than teach every round script about a jump host, forward the port through mac-lan once and hand the callers
# 127.0.0.1 as -Board: esp-write-round.ps1, android-door-chain.ps1 and pointer-lag-probe.ps1 already take -Board.
#   powershell -NoProfile -File tooling/native/board-tunnel.ps1                        # ensure the tunnel, print the address
#   powershell -NoProfile -File tooling/native/board-tunnel.ps1 -Board 192.168.31.77    # the board moved; retarget and restart
param([string]$Board = '192.168.31.98', [string]$Jump = 'mac-lan', [int]$Local = 2222, [switch]$Restart)
$ErrorActionPreference = 'Continue'
$root = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
$KEY = Join-Path $root 'retained\backups\usb-dev-key\dev2'
$held = @(Get-CimInstance Win32_Process -Filter "Name='ssh.exe'" -ErrorAction SilentlyContinue |
          Where-Object { $_.CommandLine -match ('-L ' + $Local + ':') })
$right = @($held | Where-Object { $_.CommandLine -match ([regex]::Escape($Board)) })
if ($right.Count -gt 0 -and -not $Restart) {
  Write-Output ('tunnel up (pid ' + (($right | ForEach-Object { $_.ProcessId }) -join ',') + ') to ' + $Board)
  Write-Output '127.0.0.1'
  exit 0
}
foreach ($p in $held) { Stop-Process -Id $p.ProcessId -Force -ErrorAction SilentlyContinue }
Start-Process -WindowStyle Hidden -FilePath ssh -ArgumentList (@('-N', '-i', $KEY,
  '-o', 'ServerAliveInterval=15', '-o', 'ServerAliveCountMax=4', '-o', 'ExitOnForwardFailure=yes',
  '-o', 'StrictHostKeyChecking=no', '-o', 'BatchMode=yes', '-L', ($Local.ToString() + ':' + $Board + ':2222'), $Jump))
Start-Sleep 4
$probe = (& ssh -n -p $Local -i $KEY -o StrictHostKeyChecking=no -o UserKnownHostsFile=NUL -o BatchMode=yes `
          -o LogLevel=ERROR -o ConnectTimeout=8 'root@127.0.0.1' '/usr/sbin/sysctl -n machdep.piano_bootflag' 2>&1) | Out-String
$one = ($probe -replace '\s+', ' ').Trim()
if ($one -match 'healthy|armed|watchdog') { Write-Output ('board through the tunnel: ' + $one.Substring(0, [Math]::Min(90, $one.Length))); Write-Output '127.0.0.1' }
else { Write-Output ('tunnel did not answer: ' + $one.Substring(0, [Math]::Min(120, $one.Length))); exit 1 }
