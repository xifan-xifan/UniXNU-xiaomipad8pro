<#
.SYNOPSIS
Read whether the built-in touch panel is published as an event device, and with which axis flip.

.DESCRIPTION
The owner has been bitten twice by the panel arriving with Y reversed (上下反了) and twice by touch dying outright (触摸没了,
触摸卡死), and both used to be noticed only by putting a finger on the glass. Everything except the direction is readable
from the driver, so this is the leg a round can run unattended:

  tooling/native/touch-presence-check.ps1                # against the live board address
  tooling/native/touch-presence-check.ps1 -Board 169.254.64.238
  ... -ExpectFlip 0                                      # also fail if the ADT's piano-touch-flip moved

It reads machdep.piano_touch_native (published, the matching driver, axis source, report and error counters) and
kern.bootargs (piano-touch-flip, which is what decides 上下: 0 none, 1 X, 2 Y, 3 both, anything else auto). The direction
itself still needs a finger - the last line says so and prints the value to compare against the owner's verdict.

It reads machdep.piano_touch_native and machdep.piano_touch_mt (published, the matching driver, the axis source,
the report and error counters) and the ADT's own argument line for piano-touch-flip, which is what decides the
vertical direction: 0 none, 1 X, 2 Y, 3 both, anything else auto by the panel. The direction itself still needs a
finger, so the last line prints the value the owner's verdict has to be recorded against.
     ' (0 none, 1 X, 2 Y, 3 both, auto by panel); record the owner verdict against this value.')
#>
param([string]$Board = '', [int]$SshPort = 2222, [string]$Key = 'retained\backups\usb-dev-key\dev2',
      [int]$ExpectFlip = -1, [switch]$Quiet)
$ErrorActionPreference = 'Continue'
$D = Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
Set-Location $D
function Say($m) { if (-not $Quiet) { Write-Output ((Get-Date -Format 'HH:mm:ss') + ' ' + $m) } }
function Board($cmd) {
  $out = & ssh -n -p $SshPort -i $Key -o StrictHostKeyChecking=no -o UserKnownHostsFile=$env:TEMP\piano-known-hosts `
    -o BatchMode=yes -o LogLevel=ERROR -o ConnectTimeout=10 -o ServerAliveInterval=5 "root@$Board" $cmd 2>&1
  return (($out | ForEach-Object { "$_" }) -join ' ')
}
if (-not $Board) {
  $Board = ((& D:\python3\python.exe (Join-Path $PSScriptRoot 'find-tablet.py') 2>$null) | Out-String).Trim()
  $Board = (($Board -split "`r?`n")[0]).Trim()
}
if (-not $Board) { Say 'touch: no board address'; exit 2 }
$native = Board 'sysctl -n machdep.piano_touch_native'
if ($native -notmatch 'native=') { Say ('touch: nothing readable from machdep.piano_touch_native: ' + $native.Substring(0, [Math]::Min(90, $native.Length))); exit 1 }
# kern.bootargs is clipped at 1023 bytes on this kernel, and piano-touch-flip sits past the clip on the installed ADT, so an absent value there does not mean auto: read the ADT's own line, decoded, and fall back to kern.bootargs.
$adtLine = (Board 'ioreg -l -w 0 | grep -m1 piano-boot-args-macos')
# The ADT's tail is not clipped: k27 0066 appends /chosen/piano-boot-args-NAME to DarwinBoot's line into a 4096-byte merged
# buffer (PIANO_BOOT_ARGS_SIZE in tooling/k27/piano-bootargs/piano_bootargs_policy.h) and every PE_parse_boot_argn sees both,
# while kern.bootargs deliberately answers only BOOT_LINE_LENGTH (1024). Verified on the unit at 07:40: the driver's own start
# line reads `PianoTouch: start: ... flip 0 (none)` and `orientation: flip X 0, Y 0 (piano-touch-flip; panel BOE by gpio100)`,
# so the tail's piano-touch-flip=0 is in force and the panel is pinned with no flip.
$clip = 0
$tail = ''
if ($adtLine -match 'piano-boot-args-macos" = <"(?<t>.*?)">') { $tail = $Matches['t'] }   # ioreg prints a NUL-terminated string as <"...">; a greedy match on plain quotes truncates it
if (-not $tail) { $tail = (Board 'sysctl -n kern.bootargs') }
$flip = 'absent'; $flipAt = -1
$at = $tail.IndexOf('piano-touch-flip=')
if ($at -ge 0) {
  $flipAt = $at
  if ($tail.Substring($at) -match '^piano-touch-flip=([0-3])') { $flip = $Matches[1] }
  elseif ($tail.Substring($at) -match '^piano-touch-flip=([a-z0-9]+)') { $flip = $Matches[1] }
}
$effective = $flip
$mt = Board 'sysctl -n machdep.piano_touch_mt'
$mtFrames = -1
if ($mt -match 'frames=([0-9]+)') { $mtFrames = [int]$Matches[1] }
$mtErrors = -1
if ($mt -match '(?<![a-z_])errors=([0-9]+)') { $mtErrors = [int]$Matches[1] }
function Num($name) { $m = [regex]::Match($native, ('(?<![a-z_])' + $name + '=([0-9-]+)')); if ($m.Success) { return [int]$m.Groups[1].Value } return -1 }
$published = Num 'published'
$on = Num 'on'
$errors = Num 'errors'
$republishes = Num 'republishes'
$driver = ''
if ($native -match 'driver=([A-Za-z0-9_]+)') { $driver = $Matches[1] }
$axes = ''
if ($native -match 'axes=([a-z]+)') { $axes = $Matches[1] }
$reports = Num 'reports'
Say ('touch: published=' + $published + ' on=' + $on + ' driver=' + $driver + ' axes=' + $axes +
     ' reports=' + $reports + ' errors=' + $errors + ' republishes=' + $republishes +
     ' mtFrames=' + $mtFrames + ' mtErrors=' + $mtErrors +
     ' flip=' + $flip + ' (ADT tail at ' + $flipAt + ' of ' + $tail.Length + ') effective=' + $effective +
     ' at ' + $Board)
$bad = @()
if ($published -ne 1) { $bad += 'not published' }
if ($on -ne 1) { $bad += 'not on' }
if ($driver -notmatch 'IOHIDEventDriver') { $bad += ('no event driver (' + $driver + ')') }
if ($errors -gt 0) { $bad += ('driver errors ' + $errors) }
if ($bad.Count) {
  Say ('touch: FAIL - ' + ($bad -join ', ') + '; full line: ' + $native.Substring(0, [Math]::Min(220, $native.Length)))
  exit 1
}
$accept = $flip
if ($ExpectFlip -ge 0 -and $accept -ne [string]$ExpectFlip) {
  Say ('touch: FAIL - the driver runs flip=' + $accept + ' (ADT tail at ' + $flipAt + '), this unit was accepted at ' + $ExpectFlip)
  exit 3
}
Say ('touch: published and answering; the axis direction still needs a finger, and the driver is pinned at flip=' +
     $flip + ' (0 none, 1 X, 2 Y, 3 both, auto by panel)')
exit 0
