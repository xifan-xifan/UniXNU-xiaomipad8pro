# Spend one board window without a hand on it: wait for the expected set to be running, then run the legs in the order the
# acceptance list needs, and keep going when a leg fails (a failed leg is evidence, not a reason to stop the window).
# It expects `tooling/native/flash-on-arrival.ps1` to be the thing that writes the ESP; this script only ever waits for a board
# that answers ssh and says the boot arguments it was asked to say, so it cannot grade a set that is not installed.
#   tooling/native/board-window-suite.ps1 -Prefix ul133acc -Set ul133-failoverreset -ExpectAbs 'piano-reset-to,piano-restart-failover-panic'
param([Parameter(Mandatory=$true)][string]$Prefix, [string]$Set = '', [string]$ExpectAbs = '', [string]$ExpectHas = '',
      [int]$SshPort = 2222, [int]$WaitMinutes = 300, [switch]$SkipRestart, [switch]$SkipAcceptance, [switch]$Audio,
      [string]$From = '')
$ErrorActionPreference = 'Continue'
$D = Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
Set-Location $D
$PS = 'C:\WINDOWS\System32\WindowsPowerShell\v1.0\powershell.exe'
$KEY = Join-Path $D 'retained\backups\usb-dev-key\dev2'
$UKH = '-oUserKnownHostsFile=' + (Join-Path $env:TEMP 'piano-known-hosts')
$log = Join-Path $D ('logs\' + $Prefix + '-chain.log')
function L([string]$m) { $line = (Get-Date -Format 'MM-dd HH:mm:ss') + ' | ' + $m; Add-Content -Path $log -Encoding ascii -Value $line; $line }
function Board {
  $seen = ((& D:\python3\python.exe 'tooling\native\find-tablet.py' 2>$null) | Out-String).Trim()
  if ($seen) { return (($seen -split "`r?`n")[0]).Trim() }
  return ''
}
function Ask([string]$b, [string]$cmd) {
  $SSH = @('-n', '-p', "$SshPort", '-i', $KEY, '-o', 'StrictHostKeyChecking=no', $UKH, '-o', 'BatchMode=yes', '-o', 'LogLevel=ERROR', '-o', 'ConnectTimeout=6')
  return ((& ssh @SSH ('root@' + $b) $cmd 2>&1) | Out-String)
}
# -From resumes a window whose tail was lost, so the cold boots, the switch rounds and the restart budget already paid for
# are not spent twice. A board that rebooted mid-window answers from a new link-local address, which is how a tail is lost.
$script:running = ($From -eq '')
function Leg([string]$name, [string]$file, [string[]]$argv_) {
  if (-not $script:running) {
    if ($name -ne $From) { L ('--- leg ' + $name + ': SKIPPED (-From ' + $From + ')'); return 0 }
    $script:running = $true
    L ('--- resume at leg ' + $name + ' (-From)')
  }
  L ('--- leg ' + $name + ': ' + $file + ' ' + ($argv_ -join ' '))
  $out = (& $PS -NoProfile -ExecutionPolicy Bypass -File (Join-Path $D ('tooling\native\' + $file)) @argv_ 2>&1) | Out-String
  $code = $LASTEXITCODE
  foreach ($line in (($out -split "`r?`n") | Where-Object { $_.Trim() })) { L ('    | ' + $line.Trim()) }
  L ('--- leg ' + $name + ' exit ' + $code)
  return $code
}
# No hand on the tablet means the door is the only lever that works on a boot that is alive but unreachable, and the
# watcher is already waiting to write whatever lands in ABL fastboot. So a lost board is not the end of the window: ask the
# door, and let the watcher do the write, then keep going. docs/results-2026-12-04-three-software-doors-*.
function Rescue([string]$why) {
  L ('rescue (' + $why + '): asking the console door to reset into ABL fastboot, where the watcher can reach it')
  $leaf = $Set + '.img'
  Leg 'rescue-door' 'park-exit.ps1' @('-Send', '-ImageLeaf', $leaf)
  # Two halves of this promise were not kept at 13:30: the door was asked with no image named, so park-exit refused to send,
  # and then the window waited 40 min for an ssh answer while a board the door did take sits in ABL fastboot with nothing
  # listening. Name the staged set to the door (the byte proof), and make sure something owns the ABL visit.
  # Measured 2026-12-06 15:41: a watcher armed against a board that is already in ABL fastboot wrote nothing and left within four
  # minutes, while this loop waited out its 40 min and the board sat in the door. The cheaper door goes first: a board parked by a
  # held watchdog usually has the ESP this suite just wrote, and only needs its slot re-armed and its own reboot asked for.
  if (((& (Join-Path $D 'out\pt33\platform-tools\fastboot.exe') devices 2>&1) | Out-String) -match '7ccdd855\s+fastboot') {
    L 'rescue: in ABL fastboot, so asking slot-rearm to re-arm the slot and reboot before anything is written'
    Leg 'rescue-slot' 'slot-rearm.ps1' @()
    $b0 = Board
    if ($b0) { L ('rescue: slot-rearm brought the board back at ' + $b0); return $b0 }
  }
  $rec = Join-Path $D ('out\persistent\' + $Set + '.json')
  $sha = ''
  if (Test-Path $rec) { $sha = (Get-Content $rec -Raw | ConvertFrom-Json).sha256 }
  $watching = @(Get-CimInstance Win32_Process -ErrorAction SilentlyContinue |
    Where-Object { $_.CommandLine -and $_.CommandLine -match 'flash-on-arrival\.ps1' }).Count
  $inAbl = (((& (Join-Path $D 'out\pt33\platform-tools\fastboot.exe') devices 2>&1) | Out-String) -match '7ccdd855\s+fastboot')
  if ($inAbl -and $watching -eq 0 -and $sha) {
    L ('rescue: in ABL fastboot with no watcher running, so starting one for ' + $leaf + ' ' + $sha.Substring(0, 12))
    Start-Process -WindowStyle Hidden -FilePath 'C:\WINDOWS\System32\WindowsPowerShell\v1.0\powershell.exe' -ArgumentList @(
      '-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', 'tooling\native\flash-on-arrival.ps1',
      '-Esp', ('out\persistent\' + $leaf), '-Expect', $sha, '-Tag', $Prefix, '-PstoreTag', ($Prefix + 'park'))
  }
  $until = (Get-Date).AddMinutes(40)
  while ((Get-Date) -lt $until) {
    $b = Board
    if ($b) { L ('rescue: the board answers at ' + $b); return $b }
    Start-Sleep -Seconds 60
  }
  L 'rescue: no board within 40 min of the door ask, so the window really is over'
  return ''
}
L ('=== chain ' + $Prefix + ' for set ' + $Set + ', waiting up to ' + $WaitMinutes + ' min for the board')
function Ask-Args([string]$b) {
  # kern.bootargs is the legacy 1024-byte field and drops the ADT tail (docs/boot-args-length.md), so a knob that sits past
  # byte 1024 cannot be seen there even while it is in force - which is what graded the board up to now as the wrong set.
  # The device tree keeps that tail whole under piano-boot-args-<profile>, so the two views are stitched into the one line
  # the board actually runs: the sysctl view up to where the tail starts, then the whole tail.
  $view = (Ask $b 'sysctl -n kern.bootargs').Trim()
  $tail = (Ask $b 'ioreg -l -w 0 | grep -m1 "piano-boot-args" | sed ''s/.*<"//; s/">$//''').Trim()
  if (-not $tail) { return $view }
  $mark = $tail.Substring(0, [Math]::Min(48, $tail.Length))
  $at = $view.IndexOf($mark)
  if ($at -lt 0) { return ($view + ' ' + $tail) }
  return ($view.Substring(0, $at).TrimEnd() + ' ' + $tail)
}

$want = @($ExpectAbs -split ',' | ForEach-Object { $_.Trim() } | Where-Object { $_ })
$have = @($ExpectHas -split ',' | ForEach-Object { $_.Trim() } | Where-Object { $_ })
$deadline = (Get-Date).AddMinutes($WaitMinutes)
$board = ''
while ((Get-Date) -lt $deadline) {
  $b = Board
  if ($b) {
    # Both halves matter: the arguments the kernel was handed and the reason word the boot guard is keeping.
    # `piano-boot-guard: ... (kept: piano-reset-to)` is a direct witness that the old line is still installed, even where the
    # argument itself would be hidden in the ADT tail.
    $args_ = ((Ask-Args $b) + "`n" + (Ask $b 'sysctl -n machdep.piano_boot_guard').Trim()).Trim()
    if ($args_) {
      $bad = @($want | Where-Object { $args_ -match [regex]::Escape($_) })
      $missing = @($have | Where-Object { $args_ -notmatch [regex]::Escape($_) })
      if (-not $bad -and -not $missing) { $board = $b; L ('board ' + $b + ' answers with the expected arguments (' + $args_.Length + ' B)'); break }
      L ('board ' + $b + ' is not the set this chain grades (still carrying ' + ($bad -join ',') + '; missing ' + ($missing -join ',') + ')')
    } else { L ('a board at ' + $b + ' does not answer ssh port ' + $SshPort) }
  }
  Start-Sleep -Seconds 45
}
if (-not $board) { L 'no board carrying the expected set arrived inside the window; nothing was run'; exit 1 }
if ($Set -and (Test-Path ('out\persistent\' + $Set + '.json'))) {
  # live-args-match.py takes a record and a captured kern.bootargs; called with nothing it prints its usage line and
  # returns 2, so the chain used to log a usage string as its argument evidence.
  $lf = 'logs\' + $Prefix + '-live-args.txt'
  [IO.File]::WriteAllText((Join-Path $D $lf), (Ask-Args $board))
  (& D:\python3\python.exe 'tooling\k273\live-args-match.py' ('out\persistent\' + $Set + '.json') $lf 2>&1 | Out-String) -split "`r?`n" | Where-Object { $_.Trim() } | Select-Object -First 12 | ForEach-Object { L ('  args: ' + $_.Trim()) }
} else { L 'live args: no -Set record to compare against, so the running line is left unchecked' }
# Whether a fix is on the unit at all is asked of the unit rather than of the build log, because a leg that measures a
# driver which never got the code grades as a failed fix - the ul49 rule. set-carriers writes logs/<prefix>-carriers*,
# which is where the set-identity rows read their evidence, and a board window had no producer for them at all.
Leg 'carriers' 'set-carriers.ps1' @('-Tag', ($Prefix + '-carriers'), '-SshPort', "$SshPort", '-Board', $board, '-Key', $KEY)
# The image is graded before the cable too, and under this window-s tag: esp-write-round runs the same scan and refuses
# on a MISSING, but its log lands under the guard-s tag, so the table-s own row stayed unstampable. The line a
# MISSING prints is what acceptance-summary reads, so the scan-s own output is written through untouched.
if ($Set -and (Test-Path ('out\persistent\' + $Set + '.img'))) {
  $ic = (& D:\python3\python.exe 'tooling\k273\check-image-carriers.py' ('out\persistent\' + $Set + '.img') 2>&1) -join "`r`n"
  # The approved argument set travels with the build record, and the writer logs its verdict as one daily-args: line
  # before it writes, so the table can grade a dropped knob. The same one line goes here for the image this window grades.
  $dj = 'daily-args: no build record beside the image, not checked'
  if (Test-Path ('out\persistent\' + $Set + '.json')) {
    # Not $d: PowerShell names are case-insensitive, and $D is this script-s repo root, used by every Join-Path below.
    $dar = (& D:\python3\python.exe 'tooling\k273\check-daily-args.py' ('out\persistent\' + $Set + '.json') 2>&1)
    $dj = 'daily-args: ' + (($dar | Select-Object -Last 1))
  }
  [IO.File]::WriteAllText((Join-Path $D ('logs\' + $Prefix + '-flash.log')), ($ic + "`r`n" + $dj + "`r`n"))
  $icmiss = @(($ic -split "`r`n") | Where-Object { $_ -match ': MISSING ' })
  L ('image carriers: ' + $(if ($icmiss) { (("" + $icmiss.Count) + ' MISSING: ' + (($icmiss | Select-Object -First 2) -join ' ;; ')) } else { 'all entries carried in ' + $Set + '.img' }) + ' ;; ' + $dj)
} else { L 'image carriers: no out\persistent\<Set>.img to grade' }
# Every macOS boot spends one ABL slot retry, and this chain asks for a dozen of them: the budget is refreshed before the
# restart legs and again after four of them, the way resume-and-accept does it (docs/results-2026-12-03-the-a-b-retry-budget-
# ran-out-mid-chain-and-only-a-host-refresh-opens-the-door.md).
Leg 'slot-rearm-pre' 'slot-rearm.ps1' @('-Board', $board, '-SshPort', "$SshPort", '-Key', $KEY)
if (-not $SkipRestart) {
  # The leg every acceptance line is waiting behind: a restart asked for from a detached launchd job, timed stage by stage.
  Leg 'restart' 'restart-timeline-round.ps1' @('-Name', ($Prefix + 'rst'), '-SshPort', "$SshPort")
  Leg 'slot-rearm-restarts' 'slot-rearm.ps1' @('-Board', $board, '-SshPort', "$SshPort", '-Key', $KEY)  # budget first: four restarts just spent four retries
  $b2 = Board; if (-not $b2) { $b2 = Rescue 'the restart leg' }; if ($b2) { $board = $b2 } else { L 'the board did not answer after the restart leg; the remaining legs are skipped'; exit 3 }
  Leg 'normal-restart' 'normal-restart-round.ps1' @('-Tag', ($Prefix + 'nr'), '-Tries', '4', '-Board', $board, '-SshPort', "$SshPort", '-Witness')
  $b2b = Board; if (-not $b2b) { $b2b = Rescue 'after the normal-restart leg' }; if ($b2b) { $board = $b2b } else { L 'the board did not answer after the normal-restart leg; the remaining legs are skipped'; exit 3 }
}
if (-not $SkipAcceptance) {
  Leg 'acceptance' 'acceptance-rounds.ps1' @('-Prefix', $Prefix, '-Note', $(if ($Set) { $Set } else { $Prefix }))
  # The owner's acceptance names the switch taken on the tablet itself, so the chain runs that round trip too
  # (the selector's SDAM boot flag, applied and read back by the kext; the macos entry carries piano-bootflag-write=1).
  Leg 'switch-device' 'device-switch-round.ps1' @('-Direction', 'android', '-Tag', ($Prefix + 'dv1'), '-WriteMarker', ($Prefix + '-dv1-android'), '-Board', $board)
  Leg 'switch-device-back' 'device-switch-round.ps1' @('-Direction', 'macos', '-Tag', ($Prefix + 'dv1'), '-WriteMarker', ($Prefix + '-dv2-macos'), '-MacReadMarker', ($Prefix + '-dv1-android'), '-Board', $board)
  $b3 = Board; if (-not $b3) { $b3 = Rescue 'after the device switch round trip' }; if ($b3) { $board = $b3 } else { L 'the board did not answer after the device switch round trip; the remaining legs are skipped'; exit 3 }
  # A rewritten boot_a comes back slot-successful:a no with five retries, and the legs after this one still need that budget.
  Leg 'slot-rearm' 'slot-rearm.ps1' @('-Board', $board, '-SshPort', "$SshPort")
  Leg 'hard-reset' 'hard-reset-round.ps1' @('-Marker', ($Prefix + 'hard1'), '-Dirty', '-Board', $board, '-SshPort', "$SshPort")
  $b4 = Board; if (-not $b4) { $b4 = Rescue 'after the hard-reset leg' }; if ($b4) { $board = $b4 } else { L 'the board did not answer after the hard-reset leg; the remaining legs are skipped'; exit 3 }
}
# Daily items, in the order that costs the least when one of them needs the owner in front of the glass.
Leg 'gpu' 'gpu-load-probe.ps1' @('-Seconds', '60', '-Board', $board, '-SshPort', "$SshPort", '-Run', '/System/Library/CoreServices/ScreenSaverEngine.app', '-OutJson', (Join-Path $D ('logs\' + $Prefix + '-gpu.json')))
Leg 'gpu-devices' 'gpu-device-probe.ps1' @('-Board', $board, '-SshPort', "$SshPort", '-Tag', $Prefix, '-OutJson', (Join-Path $D ('logs\' + $Prefix + '-gpudev.json')))
  Leg 'cursor-plane' 'cursor-plane-round.ps1' @('-Tag', ($Prefix + 'cp1'), '-Board', $board)   # the glyph on the DPU's own plane, not copied with the desktop
Leg 'widget-host' 'widget-host-check.ps1' @('-Tag', ($Prefix + 'wh'), '-Board', $board, '-SshPort', "$SshPort")
Leg 'overlay' 'overlay-controls-check.ps1' @('-Board', $board, '-SshPort', "$SshPort", '-Tag', ($Prefix + 'ovl'), '-Fullscreen', '-GlassOff')
# The pair below asks for two restarts of its own, so the slot budget is refilled first for the same reason the restart legs
# ask for it: an A/B that runs out of retries mid-way leaves the board in fastboot and the window is over.
Leg 'slot-rearm-glass' 'slot-rearm.ps1' @('-Board', $board, '-SshPort', "$SshPort", '-Key', $KEY)
# The re-arm reboots the board, and a rebooted board answers from a new link-local address. Without this line every leg below
# asks ssh of the address the window started with: ul195acc lost panel-content, its restore, the churn, both A/B legs, the two
# touch legs and daily to one stale address, exactly the bug the restart legs already guard against.
$b5 = Board; if (-not $b5) { $b5 = Rescue 'after the slot re-arm before the glass legs' }
if ($b5) { $board = $b5 } else { L 'the board did not answer after the slot re-arm; the remaining legs are skipped'; exit 3 }
# Does the content of a translucent panel reach the panel at all? The owner's report of 2026-12-06 is native chrome, not a web
# page: the desktop's frosted calendar shows its plate and its day grid and no day numbers (out/shots/glass-1206-1415.png, graded
# by tooling/native/widget-ink.py). The arm is Turnip 0007's framebuffer-fetch flush through /private/var/ngpu/debug/tu-debug,
# which WindowServer reads once when it opens the GPU, so the leg restarts and settles before it shoots, and the second leg puts
# the value the first one found back so the arm is a pair and not a one-way change.
Leg 'panel-content' 'tu-debug-ab.ps1' @('-Board', $board, '-SshPort', "$SshPort", '-Tag', ($Prefix + 'tufb'), '-Arm', 'sysmem,fbflushall', '-Baseline', (Join-Path $D 'out\shots\glass-1206-1415.png'))
Leg 'panel-content-back' 'tu-debug-ab.ps1' @('-Board', $board, '-SshPort', "$SshPort", '-Tag', ($Prefix + 'tuoff'), '-Restore', '-StateTag', ($Prefix + 'tufb'), '-Baseline', (Join-Path $D ('out\shots\' + $Prefix + 'tufb-panel.png')))
Leg 'fullscreen-audio' 'fullscreen-audio-round.ps1' @('-Board', $board, '-SshPort', "$SshPort", '-Tag', ($Prefix + 'churn'))
# The owner's two guesses, both armed without a reflash: Reduce Transparency on and off across the same churn, and the
# fence a swap waits on (legacy sleep versus the deadline sleep). Their table rows read logs/<prefix>-glass*-fsleg.log and
# logs/<prefix>-fence*-fsleg.log, so the tags carry those words.
Leg 'glass-ab' 'fullscreen-leg.ps1' @('-Board', $board, '-SshPort', "$SshPort", '-Tag', ($Prefix + '-glass'), '-GlassAB')
Leg 'fence-ab' 'fullscreen-leg.ps1' @('-Board', $board, '-SshPort', "$SshPort", '-Tag', ($Prefix + '-fence'), '-FenceAB')
if ($Audio) { Leg 'audio' 'daytime-audio-legs.ps1' @('-Prefix', $Prefix, '-Anytime') }
# The row the owner asked for twice - is this boot decoding the glass the way this unit is mounted. The driver answers
# that on its own, so it runs before the tap windows, which need a hand on the panel.
Leg 'touch-flip' 'touch-flip-check.ps1' @('-Board', $board, '-SshPort', "$SshPort", '-Key', $KEY, '-Tag', $Prefix)
Leg 'touch-axis' 'touch-axis-probe.ps1' @('-Board', $board, '-Judge', '-Axis', 'ud', '-Tag', $Prefix, '-Seconds', '70', '-Note', $(if ($Set) { $Set } else { $Prefix }))
Leg 'touch-axis-lr' 'touch-axis-probe.ps1' @('-Board', $board, '-Judge', '-Axis', 'lr', '-Tag', ($Prefix + 'lr'), '-Seconds', '70', '-Note', $(if ($Set) { $Set } else { $Prefix }))
# Several table rows are graded out of logs/<prefix>-daily.log - the Data read-back line with lba= and generation=, the
# measured touch-axis lines, the flip A/B - and daily-checks is the only thing that writes that file. It lived only in
# overnight-suite, so a board window could run every leg it owns and still leave those rows unstampable.
Leg 'daily' 'daily-checks.ps1' @('-Board', $board, '-SshPort', "$SshPort", '-Tag', $Prefix, '-Fullscreen', '-FlipAB', '-Ramp')
Leg 'summary' 'acceptance-summary.ps1' @('-Prefix', $Prefix, '-Set', $Set)
L ('=== chain ' + $Prefix + ' done; legs graded above, summary in logs\' + $Prefix + '-summary.md')
exit 0
