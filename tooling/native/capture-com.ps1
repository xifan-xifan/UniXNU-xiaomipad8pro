# Captures the tablet's PianoDwc3 CDC-ACM ports (piano-usb=2) on Windows, without external packages.
# Ports appear/disappear with the gadget; every byte is written raw and the open/close events are logged inline.
# Foreground (the default, what a round calls): one capture of $Seconds, and it tells any resident capture to stand aside
#   by touching logs\usb-console\.busy for the duration. A spontaneous reboot is exactly the thing a round cannot catch, so
#   between rounds run one resident capture: -Resident holds the port indefinitely, rotates the file every $RotateMinutes,
#   and hands the ports back within a second while a foreground capture wants them.
param([string]$MonitorPort='COM5',[string]$OutFile='ufs227-com.log',[int]$Seconds=200,[string[]]$ExcludePorts=@(),[switch]$Resident,[int]$RotateMinutes=30,[int]$HeartbeatSeconds=30,[switch]$Supervised,[int]$StallSeconds=240,[int]$WatchSeconds=20,[double]$YieldGraceSeconds=25)

# -File hands each token over literally, so `-ExcludePorts COM6,COM7` arrives as the single string "COM6,COM7" and
# -contains then misses every port: this is what let the resident capture take the user pipe on 2026-12-08 00:12.
$ExcludePorts = @($ExcludePorts | ForEach-Object { $_ -split ',' } | ForEach-Object { $_.Trim().ToUpperInvariant() } | Where-Object { $_ })
$ErrorActionPreference='Continue'
# Anchored on this script's own directory rather than the caller's working directory, so the marker is the same file the
# resident capture watches even when a round is started from somewhere else.
$pause = Join-Path (Join-Path (Split-Path (Split-Path $PSScriptRoot -Parent) -Parent) 'logs\usb-console') '.busy'
$sendbox = Join-Path (Split-Path -Parent $pause) '.send'
$sentbox = Join-Path (Split-Path -Parent $pause) '.sent'
function Resolve-SendLine {
  # What a verb-sender left in the mailbox, or nothing. Its first line names the port and the rest is what to type;
  # a box for another port or with an empty verb stays where it is, because a capture watching COM5 must not eat a
  # line meant for COM6. Pure, so tests/test-capture-watchdog.ps1 grades the table without a wire.
  param([string]$Text, [string]$MonitorPort)
  $lines = @(($Text -replace "`0", '') -split "`r`n|`n|`r" | Where-Object { $_ -ne '' })
  if ($lines.Count -lt 2) { return $null }
  if ($lines[0] -notmatch '^port=(\S+)$') { return $null }
  $port = $Matches[1]
  if ($port -ne $MonitorPort) { return $null }
  $verb = (($lines[1..($lines.Count - 1)]) -join ' ').Trim()
  if (-not $verb) { return $null }
  return [pscustomobject]@{ Port = $port; Line = $verb }
}
function Resolve-PauseYield {
  # What the marker says the resident should do, decided from its fields and nothing else. Pure, so
  # tests/test-capture-watchdog.ps1 can grade the table without a wire: yield hands the ports to the round,
  # capture keeps them. A foreground round advertises its open-port count as the third field, and a zero that
  # has outlived the grace is a round standing on dead ports - the board's gadget is gone, and the silence it
  # buys is the silence that lost the last words of the 2026-12-06 07:07 park (17 heartbeats of "no port
  # opened" while the board was dying, nothing captured). A sender that does not advertise (piano-console,
  # piano-shell, abl-menu-probe) keeps the old rule, because holding COM5 for its menu walk is the point.
  param([bool]$MarkerPresent, [bool]$OwnerAlive, [double]$AgeSeconds, [bool]$AdvertisesPorts, [int]$OpenPorts,
        [double]$GraceSeconds, [double]$StaleSeconds, [int]$OwnerPid = 0, [int]$SelfPid = 0)
  if (-not $MarkerPresent) { return 'capture' }
  # A capture cannot yield to the marker it wrote for somebody else. Three legs on 2026-12-08 (ul169bacc
  # cold1, cold2 and cold3) silenced their own capture this way: the round advertised ports=3, the board USB
  # gadget went away under it mid-reboot, the count in the file stayed at three, and the round spent the whole
  # boot standing down to itself while the board restarted around it.
  if ($OwnerPid -gt 0 -and $OwnerPid -eq $SelfPid) { return 'capture' }
  if (-not $OwnerAlive) { return 'capture' }
  if ($AgeSeconds -ge $StaleSeconds) { return 'capture' }
  if ($AgeSeconds -lt $GraceSeconds) { return 'yield' }
  if ($AdvertisesPorts -and $OpenPorts -eq 0) { return 'capture' }
  return 'yield'
}
function Pause-Wanted {
  # The marker's first field is the foreground capture's PID: a round that a guard or a killed shell left behind is not a round,
  # and waiting out the ten minutes for its marker silenced the resident capture through a whole boot (2026-12-01 09:54-10:31).
  if (-not (Test-Path $pause)) { return $false }
  $fields = @((Get-Content $pause -TotalCount 1 -ErrorAction SilentlyContinue) -split ' ')
  $owner = $true
  $ownerPid = 0
  if ($fields.Count -gt 0 -and $fields[0] -match '^[0-9]+$') {
    $ownerPid = [int]$fields[0]
    if (-not (Get-Process -Id ([int]$fields[0]) -ErrorAction SilentlyContinue)) { return $false }
  }
  $open = -1
  foreach ($f in $fields) { if ($f -match '^ports=(\d+)$') { $open = [int]$Matches[1] } }
  $age = ((Get-Date) - (Get-Item $pause).LastWriteTime).TotalSeconds
  $want = Resolve-PauseYield -MarkerPresent $true -OwnerAlive $owner -AgeSeconds $age -AdvertisesPorts ($open -ge 0) -OpenPorts ([Math]::Max($open, 0)) -GraceSeconds $YieldGraceSeconds -StaleSeconds 600 -OwnerPid $ownerPid -SelfPid $PID
  return ($want -eq 'yield')
}
function Segment([string]$path, [int]$secs) {
  $sw = New-Object IO.StreamWriter($path, $false, [Text.Encoding]::UTF8)
  function Log($s) { $sw.WriteLine(('### {0:HH:mm:ss.fff} {1}' -f (Get-Date), $s)); $sw.Flush() }
  $ports = @{}
  $failed = @{}
  $advertised = -1
  $lastBeat = Get-Date; $beatBytes = 0
  $deadline = (Get-Date).AddSeconds($secs)
  Log "capture start, ${secs}s"
  while ((Get-Date) -lt $deadline) {
    # Every capture yields the ports to a foreground sender, not only a resident one: a round that captures before it
    # triggers owns the console port itself, and the marker piano-console.ps1 writes could not free it, so cold3 lost
    # its own COM5 on 2026-12-05 17:38:20 and the leg died on Access denied.
    $stand = (Pause-Wanted)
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
    if ($yielded) { Log 'resuming: the round holding the marker has no port open'; $yielded = $false }
    foreach ($name in [IO.Ports.SerialPort]::GetPortNames()) {
      if ($ExcludePorts -contains $name) { continue }
      if (-not $ports.ContainsKey($name)) {
        try {
          $sp = New-Object IO.Ports.SerialPort -ArgumentList @($name, 115200, 'None', 8, 'One')
          $sp.ReadBufferSize = 65536; $sp.ReadTimeout = 100; $sp.DtrEnable = $true; $sp.RtsEnable = $true
          $sp.Open()
          $ports[$name] = $sp
          Log "OPEN $name"
          if ($name -eq $MonitorPort) {
            # The monitor only streams when it is told to (PianoDwc3: `live on|off`). A capture that opens the port and asks
            # for nothing gets the header and then silence, which is exactly how the ul130 cold leg recorded 475 bytes across
            # a restart, and how a round grades a boot it never saw. Ask once, per open, on the monitor port only.
            try { $sp.Write("live on`r"); Log "asked $name for its live stream" } catch { Log ('live-on failed on ' + $name) }
          }
          if ($failed.Remove($name) -and $Resident) { Log "back after $name" }
        } catch {
          if ((-not $failed.ContainsKey($name)) -or (((Get-Date) - $failed[$name]).TotalSeconds -gt 20)) {
            Log ('open failed ' + $name + ' : ' + $_.Exception.Message); $failed[$name] = Get-Date
          }
        }
      }
    }
    # The round and the resident decide from this count, so say it whenever it moves: a zero that outlives the grace
    # is a round standing on a dead gadget, and Resolve-PauseYield stops the resident from being silenced by it.
    if (-not $Resident -and $ports.Count -ne $advertised) {
      $advertised = $ports.Count
      try { Set-Content -Path $pause -Value ("$PID $OutFile ports=$advertised") } catch {}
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
    # A verb can be asked without taking the ports. Three parks lost the console's own last words this way (2026-12-06
    # 07:07, 13:23): the round that holds the marker opens no port, the resident stands down, and whatever the board
    # prints in that window exists nowhere. Typing it here keeps one session open and every byte in this file, and the
    # reply file is what tells the sender that its line actually went out.
    if (Test-Path $sendbox) {
      $asked = $null
      try { $asked = Resolve-SendLine -Text (Get-Content $sendbox -Raw -ErrorAction SilentlyContinue) -MonitorPort $MonitorPort } catch {}
      if ($asked -and $ports.ContainsKey($asked.Port)) {
        $verbBytes = [Text.Encoding]::ASCII.GetBytes($asked.Line + "`r").Length
        try {
          $ports[$asked.Port].Write($asked.Line + "`r")
          Log ('sent ' + $verbBytes + ' B to ' + $asked.Port + ': ' + ($asked.Line -replace '[^\x20-\x7e]', '?'))
          Set-Content -Path $sentbox -Value ((Get-Date -Format 'o') + ' ' + $asked.Port + ' ' + $verbBytes + ' ' + ($asked.Line -replace '[^\x20-\x7e]', '?'))
        } catch { Log ('send failed on ' + $asked.Port + ' : ' + $_.Exception.Message) }
        Remove-Item $sendbox -Force -ErrorAction SilentlyContinue
      }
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
# Pure, so a host test can grade the watchdog without a serial port: the supervisor has to tell "the child has not opened a
# segment yet" from "the child opened one and has gone silent". `unborn` and `stalled` are the two states that mean kill.
function Test-ResidentStall($lastWrite, $now, $limitSeconds, $began) {
  # Untyped on purpose: a [Nullable[datetime]] parameter does not arrive as a Nullable here, so `.HasValue` answered nothing
  # and every state came out 'starting' - a watchdog that can only say 'starting' never kills anything.
  if ($null -eq $lastWrite) {
    if ($null -ne $began -and (($now - $began).TotalSeconds -gt $limitSeconds)) { return 'unborn' }
    return 'starting'
  }
  if (($now - $lastWrite).TotalSeconds -gt $limitSeconds) { return 'stalled' }
  return 'ok'
}

# Is the other process part of this capture's own tree? A supervised child is the supervisor's own reader, and a guard that
# counted the supervisor made every child stand down with exit 5 inside a minute - ten deaths and the supervisor left, which is
# how the console went silent across the restart it was started for (2026-12-06 02:44-02:59,
# logs/usb-console/resident/supervisor.log: ten children, every one exited with 5). The supervisor, a sibling child, and one's
# own descendants are all the same capture, so none of them is a competitor.
function Get-ProcessAncestors([int]$start) {
  $out = @(); $cur = $start
  for ($i = 0; $i -lt 12 -and $cur; $i++) {
    $pp = (Get-CimInstance Win32_Process -Filter ('ProcessId=' + $cur) -ErrorAction SilentlyContinue).ParentProcessId
    if (-not $pp -or $pp -eq $cur -or $out -contains $pp) { break }
    $out += $pp; $cur = $pp
  }
  return $out
}
$script:MyAncestors = @(Get-ProcessAncestors $PID)
function Test-OwnCaptureTree([int]$who) {
  $a = @(Get-ProcessAncestors $who)
  if ($a -contains $PID) { return $true }
  foreach ($x in $a) { if ($script:MyAncestors -contains $x) { return $true } }
  return $false
}

# Who runs what. A resident invocation supervises until it says it is the supervised child, and that child must never reach
# the supervisor branch: on 2026-12-05 07:12 a child that did spawned a child per second - 103 in four minutes - and each of
# them held the CDC ports a round needed. The table is a function so tooling/native/tests/test-capture-watchdog.ps1 can grade
# it without starting anything.
function Resolve-ResidentBranch([bool]$IsResident, [bool]$IsSupervised) {
  if (-not $IsResident) { return 'once' }
  if ($IsSupervised) { return 'capture' }
  return 'supervisor'
}
# No casts in argument position: [bool]$Resident there is read as a type literal plus an argument, which fails the binding, leaves

# $branch empty and sends the supervisor down the one-shot branch - measured on this host on 2026-12-05 07:20.

$branch = Resolve-ResidentBranch $Resident $Supervised

if ($branch -eq 'supervisor') {
  # A resident capture can wedge inside the serial driver with the handle held: the segment stops beating, the next round's
  # piano-console.ps1 gets "Access to the path 'COM5' is denied", and the round that needed the console has no idea the
  # capture is gone. Measured on this host on 2026-12-05: the resident segment com-1205-0111.log held zero bytes from 01:11
  # to ~01:24 with a 30 s heartbeat configured, then resumed on its own. Nothing inside a wedged process can unwind it, which
  # is why the foreground branch already has an outside guard; this branch gets the same idea, one process level out. The
  # supervisor never touches a port, so it cannot wedge, and it starts a fresh child per segment.
  $dir = Join-Path (Get-Location).Path 'logs\usb-console\resident'
  if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Path $dir | Out-Null }
  $slog = Join-Path $dir 'supervisor.log'
  function SupLog([string]$m) { $line = (Get-Date -Format 'MM-dd HH:mm:ss') + ' | ' + $m; Add-Content -Path $slog -Value $line; $line }
  $exe = (Get-Process -Id $PID).Path
  $silenceLimit = [math]::Max(90, 3 * $HeartbeatSeconds)
  SupLog ('supervisor start, child ' + $exe + ', stall after ' + $StallSeconds + ' s without a write, watching every ' + $WatchSeconds + ' s')
  $killed = 0
  $quick = 0
  while ($true) {
    while (Pause-Wanted) { Start-Sleep -Seconds 2 }                      # a round owns the console; stay off it
    $began = Get-Date
    # Start-Process -PassThru hands back nothing once -WindowStyle is used, so a supervisor that cannot see its child die
    # starts another one forever. ProcessStartInfo with CreateNoWindow hands back a handle worth trusting, and a child that
    # never started is counted the same way a child that died young is: ten of either and this supervisor stands down rather
    # than fill the host with processes holding the ports.
    $psi = New-Object Diagnostics.ProcessStartInfo
    $psi.FileName = $exe
    $psi.Arguments = '-NoProfile -ExecutionPolicy Bypass -File "' + $PSCommandPath + '" -OutFile "' + $OutFile + '" -Resident -Supervised -RotateMinutes ' + $RotateMinutes + ' -HeartbeatSeconds ' + $HeartbeatSeconds
    if ($ExcludePorts) { $psi.Arguments += ' -ExcludePorts ' + ($ExcludePorts -join ',') }   # the child opens the ports, so the exclusion travels with it
    $psi.WorkingDirectory = (Get-Location).Path
    $psi.UseShellExecute = $false
    $psi.CreateNoWindow = $true
    $child = $null
    try { $child = [Diagnostics.Process]::Start($psi) } catch { SupLog ('the child would not start: ' + $_.Exception.Message) }
    if (-not $child) {
      $quick++
      SupLog ('no child to watch (' + $quick + ' in a row), waiting ' + [int][math]::Min(120, 15 * $quick) + ' s')
      if ($quick -ge 10) { SupLog 'ten children in a row never started, so the supervisor is standing down'; exit 3 }
      Start-Sleep -Seconds ([int][math]::Min(120, 15 * $quick)); continue
    }
    SupLog ('child ' + $child.Id + ' started')
    $childBegan = Get-Date
    $stop = $null
    while (-not $child.HasExited) {
      Start-Sleep -Seconds $WatchSeconds
      # Identify the child's own segment by when it was created, not by when it was last written: a child that opens a
      # segment and then says nothing is exactly the state being watched for, and a LastWriteTime filter cannot see it.
      $seg = @(Get-ChildItem (Join-Path $dir 'com-*.log') -ErrorAction SilentlyContinue | Where-Object { $_.CreationTime -ge $began.AddSeconds(-5) }) | Sort-Object LastWriteTime -Descending | Select-Object -First 1
      # Bound through variables: an empty subexpression in argument position can drop the argument and shift the rest.
      $last = if ($seg) { $seg.LastWriteTime } else { $null }
      $limit = if ($seg) { $StallSeconds } else { $silenceLimit }
      $state = Test-ResidentStall $last (Get-Date) $limit $began
      if ($state -eq 'stalled') { $stop = ('silent since ' + $seg.LastWriteTime.ToString('HH:mm:ss') + ' (' + $seg.Name + '), limit ' + $StallSeconds + ' s') }
      if ($state -eq 'unborn') { $stop = 'opened no segment within ' + [int]($silenceLimit / 60) + ' min' }
      if ($stop) {
        $killed++
        SupLog ('child ' + $child.Id + ' stopped by the supervisor: ' + $stop)
        Stop-Process -Id $child.Id -Force -ErrorAction SilentlyContinue
        Start-Sleep -Seconds 3
        break
      }
    }
    if (-not $stop -and $child.HasExited) {
      $lived = [int]((Get-Date) - $childBegan).TotalSeconds
      SupLog ('child ' + $child.Id + ' exited with ' + $child.ExitCode + ' after ' + $lived + ' s')
      if ($lived -lt 60) {
        $quick++
        if ($quick -ge 10) { SupLog 'ten children died within a minute of each other, so the supervisor is standing down'; exit 4 }
      } else { $quick = 0 }
    }
    $wait = 2
    if ($quick -gt 0) { $wait = [int][math]::Min(120, 15 * $quick) }
    Start-Sleep -Seconds $wait
  }
} elseif ($branch -eq 'capture') {
  # Two resident captures are worse than none: they take turns failing to open the port, and the loser writes
  # "standing down ... no port opened" while looking healthy from the outside. One resident per machine, and say so loudly.
  $others = @(Get-CimInstance Win32_Process -Filter "Name='pwsh.exe' or Name='powershell.exe'" -ErrorAction SilentlyContinue |
    Where-Object { $_.ProcessId -ne $PID -and $_.CommandLine -and $_.CommandLine -match 'capture-com\.ps1' -and $_.CommandLine -match '-Resident' -and -not (Test-OwnCaptureTree ([int]$_.ProcessId)) })
  if ($others.Count) {
    Write-Host ('another resident capture is already running (pid ' + (($others | ForEach-Object { $_.ProcessId }) -join ', ') + '); refusing to start a second one that would only lose the port')
    exit 5
  }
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
    Set-Content -Path $pause -Value ("$PID $OutFile ports=0")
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
