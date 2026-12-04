# Watch for the tablet to come back on any of the three paths a round can use, and say which one and when.
#   tooling/native/presence-watch.ps1 [-Minutes 20] [-Out logs\ul39-presence.log]
param([int]$Minutes = 20, [string]$Out = 'logs\ul39-presence.log', [string]$Board = '192.168.31.98',
      [int]$SshPort = 2222, [string]$Key = 'retained\backups\usb-dev-key\dev2')
. (Join-Path $PSScriptRoot 'board-up.ps1')
$D = Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
Set-Location $D
$PT = Join-Path $D 'out\pt33\platform-tools'
function L([string]$m) { Add-Content -Path $Out -Value ((Get-Date -Format 'HH:mm:ss') + ' | ' + $m) }
L 'watch start'
$end = (Get-Date).AddMinutes($Minutes)
$seen = @{}
$lanWas = $false
while ((Get-Date) -lt $end) {
  $fb = (((& (Join-Path $PT 'fastboot.exe') devices 2>&1) | Out-String) -match '7ccdd855')
  $ab = (((& (Join-Path $PT 'adb.exe') devices 2>&1) | Out-String) -match "`tdevice")
  $com = ([System.IO.Ports.SerialPort]::GetPortNames() | Measure-Object).Count
  # The Wi-Fi address is en0 here (PianoWifiEthernet), so the tablet can answer over the LAN with its USB gadget gone: without
  # this line a stall that takes the gadget and leaves the machine running reads identical to a machine that is gone (the ul46
  # gap 10:01:59-10:28 is exactly that, and stayed unattributed).
  $lan = ((& ping -n 1 -w 800 $Board 2>&1) | Out-String) -match 'TTL='
  $up = ''
  if ($lan -and $lan -ne $lanWas) {
    $r = ((& ssh -n -p $SshPort -i $Key -o StrictHostKeyChecking=no -o UserKnownHostsFile=$env:TEMP\piano-known-hosts -o BatchMode=yes `
          -o LogLevel=ERROR -o ConnectTimeout=6 -o ServerAliveInterval=5 -o ServerAliveCountMax=2 "root@$Board" ($script:UpMarkerAsk + '; uptime') 2>&1) | Out-String)
    if ($r -match $script:UpPattern) { $up = 'ssh: ' + (($r -replace '\s+', ' ').Trim()) } else { $up = 'ssh refused: ' + (($r -replace '\s+', ' ').Substring(0, [Math]::Min(120, $r.Length))).Trim() }
    $lanWas = $lan
  }
  $key = "fastboot=$fb adb=$ab comports=$com lan=$lan"
  if (-not $seen.ContainsKey($key)) { L ($key + $(if ($up) { ' | ' + $up } else { '' })); $seen[$key] = 1 }
  if ($fb -or $ab -or $com -gt 0) { L 'PRESENT: taking over is possible'; break }
  Start-Sleep -Seconds 2
}
L 'watch end'
