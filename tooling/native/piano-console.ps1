# Send one line to one of the tablet's CDC-ACM ports and print what comes back, without deciding what the port is.
# Port 0 is the kernel's console monitor (piano-usb=2: it answers 'help'); port 1 is the user pipe (/dev/pianousb).
# tooling/native/piano-shell.ps1 finds the user pipe by itself and refuses to send anything to the monitor; this names the port.
#   tooling/native/piano-console.ps1 -Port COM5 -Line help -WaitSeconds 10
param([Parameter(Mandatory=$true)][string]$Port,[Parameter(Mandatory=$true)][string]$Line,[int]$WaitSeconds=15,[string]$OutFile='')
$sp=New-Object IO.Ports.SerialPort -ArgumentList @($Port,115200,'None',8,'One')
$sp.ReadBufferSize=1048576; $sp.ReadTimeout=200; $sp.WriteTimeout=3000; $sp.DtrEnable=$true; $sp.RtsEnable=$true
# A resident console capture (capture-com.ps1 -Resident) may be holding the ports; announce ourselves with the same
# marker it watches, give it a moment to let go, and only then open.
# Anchored on this script's own directory rather than the caller's working directory, so the marker is the same file the
# resident capture watches even when a round is started from somewhere else.
$pause = Join-Path (Join-Path (Split-Path (Split-Path $PSScriptRoot -Parent) -Parent) 'logs\usb-console') '.busy'
$giveup = (Get-Date).AddSeconds(30)
while ($true) {
  if (-not (Test-Path (Split-Path -Parent $pause))) { New-Item -ItemType Directory -Path (Split-Path -Parent $pause) | Out-Null }
  Set-Content -Path $pause -Value ("$PID piano-console $Port")
  Start-Sleep -Milliseconds 700
  try { $sp.Open(); break } catch { if ((Get-Date) -gt $giveup) { throw } }
}
try{
  $sp.DiscardInBuffer()
  $sp.Write($Line + "`r")
  $sb=New-Object Text.StringBuilder; $end=(Get-Date).AddSeconds($WaitSeconds); $last=Get-Date
  while((Get-Date) -lt $end){
    if($sp.BytesToRead -gt 0){
      $n=$sp.BytesToRead; $b=New-Object byte[] $n; $r=$sp.Read($b,0,$n)
      $sb.Append([Text.Encoding]::UTF8.GetString($b,0,$r)) | Out-Null; $last=Get-Date
    } elseif($sb.Length -gt 0 -and ((Get-Date)-$last).TotalMilliseconds -ge 1500){ break }
    Start-Sleep -Milliseconds 30
  }
  $text=$sb.ToString()
  if($OutFile -ne ''){ [IO.File]::AppendAllText($OutFile,$text) }
  $text
} finally { $sp.Close(); if (Test-Path $pause) { Remove-Item $pause -Force -ErrorAction SilentlyContinue } }
