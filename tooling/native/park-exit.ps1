# The parked restart, named and - on a set that carries the door - ended without a hand.
# The shape, measured three times (2026-12-05 02:15, 04:14, 04:46): no ssh, no adb, no fastboot, and the console still printing
# driver lines with its kernel clock advancing. In that state the board answers to nothing a host can send, because the restart
# paths that could end it go through userspace, and the console's own `reset` only worked once the driver took the watchdog
# itself (package/PianoDwc3/ResetDoor.h, 322a3c95). A set without that code is told so here and left alone, because sending it
# `reset` is what created the park at 04:46.
#   tooling/native/park-exit.ps1 [-ImageLeaf ul121-resetdoor.img] [-Send] [-Minutes 6]
#   tooling/native/test-park-exit.ps1        the classification table and the needle scan, with no board and no wire
param([string]$Port = 'COM5', [string]$Board = '', [int]$SshPort = 2222, [string]$ImageLeaf = '', [switch]$Send,
      [int]$ConsoleSeconds = 12, [int]$ReturnMinutes = 6, [switch]$SelfTest)
$ErrorActionPreference = 'Continue'
$D = Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
Set-Location $D
$KEY = Join-Path $D 'retained\backups\usb-dev-key\dev2'
$UKH = Join-Path $env:TEMP 'piano-known-hosts'
$F = Join-Path $D 'out\pt33\platform-tools\fastboot.exe'
$ADB = Join-Path $D 'out\pt33\platform-tools\adb.exe'
$log = Join-Path $D 'logs\park-exit.log'
function L([string]$m) { $line = (Get-Date -Format 'MM-dd HH:mm:ss') + ' | ' + $m; Add-Content -Path $log -Value $line; $line }
# What the four doors say, graded into one state. The console is counted because a parked board is not a dead one: its kernel
# keeps logging, and the difference decides whether a reset is worth asking for at all.
function Classify-Board {
  param([bool]$Fastboot, [bool]$Ssh, [bool]$Adb, [int]$ConsoleBytes, [bool]$ConsoleReadable = $true)
  if ($Fastboot) { return [pscustomobject]@{ State = 'abl'; Wording = 'the unit is in ABL fastboot, where the ESP is writable and no reset is needed' } }
  if ($Ssh) { return [pscustomobject]@{ State = 'macos'; Wording = 'macOS answers on ssh, so this is not the parked state' } }
  if ($Adb) { return [pscustomobject]@{ State = 'android'; Wording = 'HyperOS answers on adb' } }
  if (-not $ConsoleReadable) { return [pscustomobject]@{ State = 'console-locked'; Wording = 'no door answers and the console port would not open even after the pause marker, so the board cannot be graded from the console' } }
  if ($ConsoleBytes -gt 0) { return [pscustomobject]@{ State = 'parked-alive'; Wording = ('no door answers and the console still wrote ' + $ConsoleBytes + ' B: a kernel with no userspace') } }
  return [pscustomobject]@{ State = 'dark'; Wording = 'nothing answers and the console wrote nothing: the board is off, asleep or unplugged, and a reset verb would be a guess' }
}
# A needle in the staged image, read in 4 MB chunks so a 1 GiB ESP does not have to fit in memory. The overlap keeps a literal
# that straddles a chunk boundary from being missed.
function Test-NeedleInImage {
  param([string]$Leaf, [string]$Needle)
  if (-not $Leaf) { return $null }
  $p = Join-Path (Join-Path $D 'out\persistent') $Leaf
  $p = if ([IO.Path]::IsPathRooted($Leaf)) { $Leaf } else { Join-Path (Join-Path $D 'out\persistent') $Leaf }
  if (-not (Test-Path $p)) { return $null }
  $bytes = [Text.Encoding]::UTF8.GetBytes($Needle)
  $chunk = 4MB; $overlap = $bytes.Length - 1
  $fs = [IO.File]::OpenRead($p); try {
    $buf = New-Object byte[] ($chunk + $overlap)
    $carried = $false
    while ($true) {
      $read = 0; $want = $chunk + $overlap
      while ($want -gt 0) { $n = $fs.Read($buf, $read, $want); if ($n -le 0) { break }; $read += $n; $want -= $n }
      if ($read -le 0) { break }
      for ($i = 0; $i -le $read - $bytes.Length; $i++) {
        $hit = $true
        for ($j = 0; $j -lt $bytes.Length; $j++) { if ($buf[$i + $j] -ne $bytes[$j]) { $hit = $false; break } }
        if ($hit) { $carried = $true; break }
      }
      if ($carried -or $read -lt $chunk + $overlap) { break }
      $null = $fs.Seek($chunk - $overlap, [IO.SeekOrigin]::Current)
    }
    return $carried
  } finally { $fs.Dispose() }
}
if ($SelfTest) {
  $t = @()
  $t += ,@((Classify-Board -Fastboot $true -Ssh $true -Adb $true -ConsoleBytes 10).State, 'abl')
  $t += ,@((Classify-Board -Fastboot $false -Ssh $true -Adb $false -ConsoleBytes 0).State, 'macos')
  $t += ,@((Classify-Board -Fastboot $false -Ssh $false -Adb $true -ConsoleBytes 0).State, 'android')
  $t += ,@((Classify-Board -Fastboot $false -Ssh $false -Adb $false -ConsoleBytes 4096).State, 'parked-alive')
  $t += ,@((Classify-Board -Fastboot $false -Ssh $false -Adb $false -ConsoleBytes 0 -ConsoleReadable $false).State, 'console-locked')
  $t += ,@((Classify-Board -Fastboot $false -Ssh $false -Adb $false -ConsoleBytes 0).State, 'dark')
  $bad = @($t | Where-Object { $_[0] -ne $_[1] })
  $leaf = 'parkexit-selftest-' + [guid]::NewGuid().ToString('N').Substring(0, 8) + '.img'
  $tmp = Join-Path $env:TEMP $leaf
  $body = [Text.Encoding]::UTF8.GetBytes('usb-console reset')
  [IO.File]::WriteAllBytes($tmp, (New-Object byte[] 5) + $body + (New-Object byte[] 5))
  $found = Test-NeedleInImage -Leaf $tmp -Needle 'usb-console reset'
  $miss = Test-NeedleInImage -Leaf $tmp -Needle 'a needle nobody compiled'
  $absent = Test-NeedleInImage -Leaf (Join-Path $env:TEMP 'no-such-image-on-this-host.img') -Needle 'x'
  Remove-Item $tmp -Force -ErrorAction SilentlyContinue
  if (-not $found) { $bad += 'a needle sitting in the file was not found' }
  if ($miss) { $bad += 'a needle that is not in the file was reported as carried' }
  if ($null -ne $absent) { $bad += 'a missing image must grade as unknown, not ' + $absent }
  if ($bad.Count) { $bad | ForEach-Object { 'FAIL: ' + $(if ($_ -is [array]) { $_[0] + ' should be ' + $_[1] } else { $_ }) }; exit 1 }
  'ok: the parked state is named from the four doors, and an image is graded by the bytes it actually holds'
  exit 0
}
# The doors, read in one pass.
$fw = ((& $F devices 2>&1) | Out-String)
$adb = ((& $ADB devices 2>&1) | Out-String)
$ssh = ''
if ($Board) {
  $ssh = ((& ssh -n -p $SshPort -i $KEY -o StrictHostKeyChecking=no -o UserKnownHostsFile=$UKH -o BatchMode=yes -o LogLevel=ERROR -o ConnectTimeout=6 ('root@' + $Board) 'uptime' 2>&1) | Out-String)
}
$bytes = 0
$bytes = 0
$consoleReadable = $true
# The same call the other rounds use: it announces itself with the pause marker the resident capture watches, so it can open the
# port while a capture is running, and it collects everything the port said - which in a parked boot is the kernel's own log.
$tmp = Join-Path $env:TEMP ('park-exit-console-' + (Get-Date -Format 'HHmmss') + '.log')
Remove-Item $tmp -ErrorAction SilentlyContinue
try {
  & (Join-Path $D 'tooling\native\piano-console.ps1') -Port $Port -Line 'uptime' -WaitSeconds $ConsoleSeconds -OutFile $tmp | Out-Null
  if (Test-Path $tmp) { $bytes = (Get-Item $tmp).Length }
} catch {
  $consoleReadable = $false
  L ('the console on ' + $Port + ' would not open even with the pause marker: ' + $_.Exception.Message)
} finally { Remove-Item $tmp -ErrorAction SilentlyContinue }
$state = Classify-Board -Fastboot ($fw -match 'fastboot') -Ssh ($ssh -match 'load averages') -Adb ($adb -match '\sdevice(\s|$)') -ConsoleBytes $bytes -ConsoleReadable $consoleReadable
L ($state.State + ': ' + $state.Wording)
if ($state.State -ne 'parked-alive') { Write-Output ($state.State + ': ' + $state.Wording); exit $(if ($state.State -eq 'macos') { 0 } else { 5 }) }
$needle = 'usb-console reset'
$carried = Test-NeedleInImage -Leaf $ImageLeaf -Needle $needle
if ($null -eq $carried) { L ('the staged image was not named or not on this host, so the door cannot be proven from bytes: -ImageLeaf <leaf.img> is how it is proven') }
else { L ($(if ($carried) { ('the staged ' + $ImageLeaf + ' carries the door (the console reset takes the watchdog with it)') } else { ('the staged ' + $ImageLeaf + ' does NOT carry the door: asking it for a reset is what created the park of 04:46') })) }
if (-not $Send) { Write-Output 'parked-alive; nothing sent (-Send is the switch that asks the console for the reset)'; exit 2 }
if (-not $carried) { Write-Output 'parked-alive; refused to send, because the staged image does not prove the door is in it'; exit 6 }
& (Join-Path $D 'tooling\native\piano-console.ps1') -Port $Port -Line 'reset' -WaitSeconds 8 -NoReply | Out-Null
L 'reset asked on the console; the driver takes the watchdog with it, so the bite ends this boot 32 s later at the latest'
$end = (Get-Date).AddMinutes($ReturnMinutes); $seen = ''
while ((Get-Date) -lt $end) {
  $fw = ((& $F devices 2>&1) | Out-String)
  if ($fw -match 'fastboot') { $seen = 'abl'; break }
  if ($Board) {
    $ssh = ((& ssh -n -p $SshPort -i $KEY -o StrictHostKeyChecking=no -o UserKnownHostsFile=$UKH -o BatchMode=yes -o LogLevel=ERROR -o ConnectTimeout=6 ('root@' + $Board) 'uptime' 2>&1) | Out-String)
    if ($ssh -match 'load averages') { $seen = 'macos'; break }
  }
  Start-Sleep -Seconds 10
}
if (-not $seen) { L ('no board came back inside ' + $ReturnMinutes + ' min of the asked reset'); Write-Output 'no return after the asked reset'; exit 7 }
L ('the board came back as ' + $seen + ' after the asked reset, with no hand on the power button')
Write-Output ('came back as ' + $seen)
exit 0
