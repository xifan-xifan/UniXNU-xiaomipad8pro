# Watch the ESP boot menu on the serial console: reboot into it and send exactly one key so the countdown breaks,
# then read without selecting anything. Never sends a menu selection - the caller picks the entry afterwards.
# tooling/native/piano-console.ps1 is for one line; this one holds the port open across the 3 s countdown.
param([string]$Port = 'COM5', [string]$OutFile = 'logs\usb-console\abl-menu-com.log', [int]$ListenSeconds = 45,
      [string]$Id = '7ccdd855', [string]$Fastboot = 'out\pt33\platform-tools\fastboot.exe', [string]$Key = ' ',
      [switch]$NoReboot)
$ErrorActionPreference = 'Continue'
Set-Location $PSScriptRoot\..\..
function Log($m) { ('{0:HH:mm:ss} {1}' -f (Get-Date), $m) | Add-Content -Path $OutFile -Encoding UTF8 }
New-Item -ItemType Directory -Force -Path (Split-Path $OutFile) | Out-Null
$p = New-Object IO.Ports.SerialPort $Port, 115200, 'None', 8, 'One'
$p.ReadTimeout = 500; $p.DtrEnable = $true; $p.RtsEnable = $true
$p.Open()
Log ("port $Port open, listening $ListenSeconds s" + $(if ($NoReboot) { ' (no reboot)' } else { '' }))
if (-not $NoReboot) { Start-Sleep -Milliseconds 300; & $Fastboot -s $Id reboot 2>&1 | Out-Null; Log 'fastboot reboot sent' }
$end = (Get-Date).AddSeconds($ListenSeconds)
$sent = $false
while ((Get-Date) -lt $end) {
  try {
    $line = $p.ReadLine()
    Log ("| $line")
    if (-not $sent -and $line -match 'any key|timeout|menu|boot:') {
      $p.Write($Key); $sent = $true; Log "sent one '$Key' after the banner"
    }
  } catch [TimeoutException] { }
}
if (-not $sent) { Log 'banner never seen, nothing sent' }
$p.Close()
Log 'menu probe finished (no selection sent)'