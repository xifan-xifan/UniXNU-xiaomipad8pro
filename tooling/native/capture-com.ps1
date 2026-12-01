# Captures the tablet's PianoDwc3 CDC-ACM ports (piano-usb=2) on Windows, without external packages.
# Ports appear/disappear with the gadget; every byte is written raw and the open/close events are logged inline.
# Foreground (the default, what a round calls): one capture of $Seconds, and it tells any resident capture to stand aside
#   by touching logs\usb-console\.busy for the duration. A spontaneous reboot is exactly the thing a round cannot catch, so
#   between rounds run one resident capture: -Resident holds the port indefinitely, rotates the file every $RotateMinutes,
#   and hands the ports back within a second while a foreground capture wants them.
param([string]$OutFile='ufs227-com.log',[int]$Seconds=200,[string[]]$ExcludePorts=@(),[switch]$Resident,[int]$RotateMinutes=30,[int]$HeartbeatSeconds=30)
$ErrorActionPreference='Continue'
# Anchored on this script's own directory rather than the caller's working directory, so the marker is the same file the
# resident capture watches even when a round is started from somewhere else.
$pause = Join-Path (Join-Path (Split-Path (Split-Path $PSScriptRoot -Parent) -Parent) 'logs\usb-console') '.busy'
function Pause-Wanted {
  # The marker's first field is the foreground capture's PID: a round that a guard or a killed shell left behind is not a round,
  # and waiting out the ten minutes for its marker silenced the resident capture through a whole boot (2026-12-01 09:54-10:31).
  if (-not (Test-Path $pause)) { return $false }
  $fields = (Get-Content $pause -TotalCount 1 -ErrorAction SilentlyContinue) -split ' '
  if ($fields.Count -gt 0 -and $fields[0] -match '^[0-9]+$') {
    if (-not (Get-Process -Id ([int]$fields[0]) -ErrorAction SilentlyContinue)) { return $false }
  }
  return ((Get-Date) - (Get-Item $pause).LastWriteTime).TotalMinutes -lt 10      # an older marker is a crashed capture, not a round
}
function Segment([string]$path, [int]$secs) {
  $sw = New-Object IO.StreamWriter($path, $false, [Text.Encoding]::UTF8)
  function Log($s) { $sw.WriteLine(('### {0:HH:mm:ss.fff} {1}' -f (Get-Date), $s)); $sw.Flush() }
  $ports = @{}
  $failed = @{}
  $lastBeat = Get-Date; $beatBytes = 0
  $deadline = (Get-Date).AddSeconds($secs)
  Log "capture start, ${secs}s"
  while ((Get-Date) -lt $deadline) {
    $stand = $Resident -and (Pause-Wanted)
    if ($stand) {
      foreach ($p in @($ports.Values)) { try { $p.Close() } catch {} }
      if ($ports.Count -gt 0 -or -not $yielded) { Log 'yielding the ports to a foreground capture'; $yielded = $true }
      if (((Get-Date) - $lastBeat).TotalSeconds -ge $HeartbeatSeconds) {
        $age = 0.0
        if (Test-Path $pause) { $age = [math]::Round(((Get-Date) - (Get-Item $pause).LastWriteTime).TotalSeconds, 1) }
        Log ('standing down: the marker is ' + $age + ' s old, no port opened')
        $lastBeat = Get-Date
      }
      $ports.Clear(); Start-Sleep -Milliseconds 500; $deadline = (Get-Date).AddSeconds($secs); continue
    }
    $yielded = $false
    foreach ($name in [IO.Ports.SerialPort]::GetPortNames()) {
      if ($ExcludePorts -contains $name) { continue }
      if (-not $ports.ContainsKey($name)) {
        try {
          $sp = New-Object IO.Ports.SerialPort -ArgumentList @($name, 115200, 'None', 8, 'One')
          $sp.ReadBufferSize = 65536; $sp.ReadTimeout = 100; $sp.DtrEnable = $true; $sp.RtsEnable = $true
          $sp.Open()
          $ports[$name] = $sp
          Log "OPEN $name"
          if ($failed.Remove($name) -and $Resident) { Log "back after $name" }
        } catch {
          if ((-not $failed.ContainsKey($name)) -or (((Get-Date) - $failed[$name]).TotalSeconds -gt 20)) {
            Log ('open failed ' + $name + ' : ' + $_.Exception.Message); $failed[$name] = Get-Date
          }
        }
      }
    }
    foreach ($k in @($ports.Keys)) {
      $sp = $ports[$k]
      if (-not $sp.IsOpen) { Log "CLOSED $k"; $ports.Remove($k); continue }
      try {
        while ($sp.BytesToRead -gt 0) {
          $n = $sp.BytesToRead
          $buf = New-Object byte[] $n
          $r = $sp.Read($buf, 0, $n)
          if ($r -le 0) { break }
          $sw.Write([Text.Encoding]::ASCII.GetString($buf, 0, $r)); $sw.Flush(); $beatBytes += $r
        }
      } catch { Log ("read error $k : " + $_.Exception.Message); try { $sp.Close() } catch {}; $ports.Remove($k) }
    }
    if (((Get-Date) - $lastBeat).TotalSeconds -ge $HeartbeatSeconds) {
      # The beat is what tells a reader whether the capture is alive but idle or wedged inside a port call:
      # a boot that prints nothing and a loop that never returns used to look identical in these files.
      Log ("alive: " + $ports.Count + " port(s) open, " + $beatBytes + " byte(s) since the last beat")
      $lastBeat = Get-Date; $beatBytes = 0
    }
    Start-Sleep -Milliseconds 40
  }
  foreach ($sp in @($ports.Values)) { try { $sp.Close() } catch {} }
  Log 'capture end'
  $sw.Close()
}
if ($Resident) {
  $dir = Join-Path (Get-Location).Path 'logs\usb-console\resident'
  if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Path $dir | Out-Null }
  while ($true) {
    while (Pause-Wanted) { Start-Sleep -Seconds 2 }                      # a round owns the console; stay off it
    $f = Join-Path $dir ("com-" + (Get-Date -Format 'MMdd-HHmm') + '.log')
    Segment $f ([math]::Max(60, $RotateMinutes * 60))
    Start-Sleep -Seconds 2
  }
} else {
  # A port call can wedge inside the serial driver with the handle held, and a wedged capture then
  # denies COM5 to the next round's piano-console.ps1 ("Access to the path 'COM5' is denied") while
  # writing nothing itself. Nothing inside this process can unwind that, so a detached guard ends it.
  # A job runs in its own process: it survives a wedge here and dies with a normal exit. Start-Process
  # -PassThru hands back nothing once -WindowStyle is used, which left a guard alive after the capture.
  $guard = $null
  try {
    if (-not (Test-Path (Split-Path -Parent $pause))) { New-Item -ItemType Directory -Path (Split-Path -Parent $pause) | Out-Null }
    Set-Content -Path $pause -Value ("$PID $OutFile")
    $guard = Start-Job -ArgumentList $PID, ($Seconds + 120) -ScriptBlock {
      param($target, $wait)
      Start-Sleep -Seconds $wait
      Stop-Process -Id $target -Force -ErrorAction SilentlyContinue
    }
    if ([IO.Path]::IsPathRooted($OutFile)) { $log = $OutFile } else { $log = Join-Path (Get-Location).Path $OutFile }   # Join-Path in 5.1 glues an absolute child onto the cwd instead of using it, which used to throw here and leave the boot uncaptured
    Segment $log $Seconds
  } finally {
    if ($guard) { Remove-Job $guard -Force -ErrorAction SilentlyContinue }  # Stop-Job waits for Start-Sleep to end
    if (Test-Path $pause) { Remove-Item $pause -Force -ErrorAction SilentlyContinue }
  }
}
