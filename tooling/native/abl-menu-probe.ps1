# One process that both talks to and listens on the tablet's CDC console across a restart, because the port is
# exclusive: capture-com.ps1 and piano-console.ps1 cannot share it. Opens the port, sends one console line, then keeps
# reading and re-opening while the gadget disappears (ABL) and comes back, and sends a single key the moment the boot
# menu's banner shows. It never sends a menu selection.
param([string]$Port = 'COM5', [string]$OutFile = 'logs\usb-console\abl-menu-com.log', [int]$ListenSeconds = 170,
      [string]$Trigger = 'console-reset', [string]$ConsoleLine = 'reset', [string]$Key = ' ',
      [string]$Banner = '(?i)press any key|press a key to|boot menu|choose an entry|timeout: \d|select an entry', [switch]$NoKey)
$ErrorActionPreference = 'Continue'
Set-Location $PSScriptRoot\..\..
if (-not [IO.Path]::IsPathRooted($OutFile)) { $OutFile = Join-Path (Get-Location).Path $OutFile }
New-Item -ItemType Directory -Force -Path (Split-Path $OutFile) | Out-Null
$sw = New-Object IO.StreamWriter($OutFile, $false, [Text.Encoding]::UTF8)
function Log($s) { $sw.WriteLine(('### {0:HH:mm:ss.fff} {1}' -f (Get-Date), $s)); $sw.Flush() }
# A resident capture (capture-com.ps1 -Resident) holds the CDC ports and lets go only while logs\usb-console\.busy
# exists, so announce ourselves for the whole listen window: this probe re-opens the port across the restart, and
# without the marker it reported "port never opened" and called the boot menu silent when the port was merely busy
# (ul73acc-menu1 at 05:41:58).
$pause = Join-Path (Split-Path $OutFile -Parent) ".busy"
Set-Content -Path $pause -Value ("$PID abl-menu-probe $Port")
$sp = $null; $buf = New-Object Text.StringBuilder; $sent = $false; $triggered = $false; $opened = 0
$deadline = (Get-Date).AddSeconds($ListenSeconds)
Log ("probe start ${ListenSeconds}s, port $Port, trigger $Trigger, key send " + $(if ($NoKey) { "off" } { "on banner: $Banner" }))
while ((Get-Date) -lt $deadline) {
  if (-not $sp -or -not $sp.IsOpen) {
    if ($sp) { try { $sp.Dispose() } catch { }; $sp = $null }
    try {
      $sp = New-Object IO.Ports.SerialPort -ArgumentList @($Port, 115200, 'None', 8, 'One')
      $sp.ReadBufferSize = 65536; $sp.ReadTimeout = 100; $sp.WriteTimeout = 1000; $sp.DtrEnable = $true; $sp.RtsEnable = $true
      $sp.Open(); $opened++
      Log "OPEN $Port (open #$opened)"
      if (-not $triggered -and $Trigger -eq 'console-reset') {
        $sp.Write($ConsoleLine + "`r`n"); $triggered = $true; Log "console sent '$ConsoleLine'"
      }
    } catch { $sp = $null; Start-Sleep -Milliseconds 200; continue }
  }
  try {
    while ($sp.BytesToRead -gt 0) {
      $n = $sp.BytesToRead; $b = New-Object byte[] $n; $got = $sp.Read($b, 0, $n)
      for ($i = 0; $i -lt $got; $i++) {
        $c = [char]$b[$i]
        if ($c -eq "`n" -or $c -eq "`r") {
          $line = $buf.ToString(); $buf.Clear() | Out-Null
          if ($line.Trim().Length) {
            Log ("| " + $line)
            if (-not $sent -and -not $NoKey -and $line -match $Banner) {
              $sp.Write($Key); $sent = $true; Log ("banner matched, sent one '" + $Key + "' (no selection sent)")
            }
          }
        } else { $buf.Append($c) | Out-Null }
      }
    }
  } catch [TimeoutException] { } catch { Log ('read stopped: ' + $_.Exception.Message); try { $sp.Dispose() } catch { }; $sp = $null }
  Start-Sleep -Milliseconds 60
}
if ($sp) { try { $sp.Dispose() } catch { } }
if (-not $triggered) { Log 'trigger never sent (port never opened)' }
if (-not $sent -and -not $NoKey) { Log 'banner never seen, no key sent' }
Remove-Item -LiteralPath $pause -ErrorAction SilentlyContinue
Log 'probe end'
$sw.Close()
