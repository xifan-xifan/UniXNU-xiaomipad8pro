# Write one ESP image to the tablet and prove the boot that follows it, unattended: no key presses, no user step.
#   tooling/native/esp-write-round.ps1 -ESP ul26-shot.img -Expect 17fa24a1... -Tag ul26
# Phases: verify the local image -> write a marker in macOS -> COM5 'reset fastboot' into ABL -> maint-session ESP-only write
# -> console-captured first boot -> marker read back -> the diagnostics the caller asked for. -Board is the Wi-Fi address,
# because after `fastboot reboot` the link-local 169.254.80.2 stops answering for minutes (logs/../../docs/results-2026-11-29-the-install-set-is-ul25-quiet-*.md).
param([Parameter(Mandatory=$true)][string]$ESP,[Parameter(Mandatory=$true)][string]$Expect,[string]$Tag='ul',
      [string]$Session='',
      [string]$Board='192.168.31.98',[string[]]$Diag=@('dpu-snapshot','shot'),[switch]$FromAbl,[switch]$AllowTouchFlip,[switch]$AllowCarrier,[switch]$ViaFastboot)
. (Join-Path $PSScriptRoot 'board-up.ps1')
Set-Location (Join-Path $PSScriptRoot '..\..')
$script:Addr = $Board
$script:AddrResolved = $false
$LOG = "logs\$Tag-flash.log"
function L([string]$m) { Add-Content -Path $LOG -Value ((Get-Date -Format 'HH:mm:ss') + ' | ' + $m) }
$F = "out\pt33\platform-tools\fastboot.exe"; $ID = '7ccdd855'; $KEY = 'retained\backups\usb-dev-key\dev2'
function Str($b) { ($b | ForEach-Object { "$_" }) -join ' ' }
function Board($c) { Str (& ssh -n -p 2222 -i $KEY -o StrictHostKeyChecking=no -o UserKnownHostsFile=$env:TEMP\piano-known-hosts -o BatchMode=yes -o LogLevel=ERROR -o ConnectTimeout=10 -o ServerAliveInterval=5 -o ServerAliveCountMax=3 ('root@' + $script:Addr) $c 2>&1) }
# The address is looked up again while waiting, and not from the network: this unit has no Wi-Fi join until airportd issues a
# SET20 (docs/drivers/wifi-toggle-rejoin.md), and the USB gadget's link-local address is chosen afresh every boot, so the one
# address a round was started with is usually the wrong one after a flash. The root pipe answers whatever the network state is,
# so it is what says where en1 is now (tooling/native/board-address.ps1). Measured on 2026-12-08: ul163 was written at 23:06
# and booted into a working desktop, and the round still said FAIL-4 because 192.168.31.98 had no lease to answer with.
function Usb-Addr {
  $a = (& powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $PSScriptRoot 'board-address.ps1') -Address 2>&1)
  (($a | ForEach-Object { "$_" }) | Where-Object { $_ -match '^\s*\d+\.\d+\.\d+\.\d+\s*$' } | Select-Object -First 1)
}
function Try-Usb-Addr {
  $a = (Usb-Addr)
  if ($a -and $a.Trim() -ne $script:Addr) { $script:Addr = $a.Trim(); L ('address now: ' + $script:Addr) }
}
function Fb() { (Str (& $F devices 2>&1)) -match $ID }
function Wait-Board([int]$lim) { $e = (Get-Date).AddSeconds($lim); $n = 0; while ((Get-Date) -lt $e) {
  # A silent ssh failure used to look exactly like a slow board: the round sat here for the whole budget and then said
  # only FAIL-1 board not reachable. Say what the board actually answered, every minute.
  $r = Board $script:UpMarkerAsk
  if ($r -match $script:UpPattern) { return $true }
  if ((-not $script:AddrResolved) -or (($n % 3) -eq 2)) { Try-Usb-Addr; $script:AddrResolved = $true }
  if (($n % 6) -eq 0) { L ('wait-board: ' + $n + ' tries, the board said: ' + (($r -join ' ') -replace '[ ]+', ' ')) }
  $n++; Start-Sleep 10
 }; return $false }
function Sha([string]$p) { $h = [Security.Cryptography.SHA256]::Create(); $fs = [IO.File]::OpenRead($p); try { ([BitConverter]::ToString($h.ComputeHash($fs)) -replace '-','').ToLower() } finally { $fs.Dispose() } }
# A spent retry budget makes ABL answer every load with Load Error - a RAM image, a partition, before a write or after
# one - and the round then reads as a broken image. fastboot --set-active=a writes A/B metadata only, and it is the
# repair the unit has needed since ul6: see results-2026-11-28-ul8-audio-level-8 and results-2026-12-06-the-abl-door.
# Every native macOS boot spends one of the seven (tooling/native/burn-retries-to-abl.ps1), so after a day of rounds the
# budget is spent again, and it has to be opened before anything asks ABL to load - hence the call before phase 3.
function Open-Door([string]$when) {
  $door = (Str (& $F -s $ID getvar slot-retry-count:a 2>&1)) -replace ' Finished.*',''
  L ('door (' + $when + '): ' + $door)
  if ($door -match 'slot-retry-count:a:\s*0(\s|$)') { L ('the budget is spent, opening the door: ' + (Str (& $F -s $ID --set-active=a 2>&1))) }
}

L ("phase 0: $ESP")
if (-not (Test-Path "out\persistent\$ESP")) { L "FAIL-0 $ESP missing"; exit 5 }
$got = Sha "out\persistent\$ESP"
L ("sha256 $ESP = $got")
if ($got -ne $Expect) { L "FAIL-0 sha mismatch, expected $Expect"; exit 6 }
$rec = 'out\persistent\' + $ESP.Replace('.img', '.json')
if (Test-Path $rec) {
  $d = (& python tooling\k273\check-daily-args.py $rec 2>&1)
  L ('daily-args: ' + (($d | Select-Object -Last 1)))
  # The approved daily set is a decision the owner made, and a rebuild inherits whatever the base had, so an argument that was
  # dropped once stays dropped. Say so before the cable rather than after the boot.
  if ($LASTEXITCODE -ne 0 -and -not $AllowCarrier) { L 'FAIL-0b the image drops an approved daily argument; rebuild with --arg, or pass -AllowCarrier when moving that knob is the point of the round'; exit 8 }
} else { L 'daily-args: no build record beside the image, not checked' }
# The arguments surviving a rebuild is one half of the story: the ESP builder also copies the previous ESP's payload, so
# code can leave a build and take every later image with it. That is how the audio guard was absent from the unit every
# fullscreen round was graded on, while its boot argument kept looking fine. Grade the bytes about to be written.
$ic = (& python tooling\k273\check-image-carriers.py "out\persistent\$ESP" 2>&1)
foreach ($line in $ic) { L ('image-carriers: ' + $line) }
if ($LASTEXITCODE -eq 3 -and -not $AllowCarrier) { L 'FAIL-0d the image lacks a fix the rounds are graded on: rebuild the payload, or pass -AllowCarrier when the missing fix is the point of the round'; exit 7 }
# The touch axis is the leg only a finger can grade, so it is the leg that ships wrong in silence: piano-touch-flip moved
# four times and the reversed Y went back onto the board each time, because nothing compared the new image with the last
# verdict a finger actually gave. Refuse the write when this image moves piano-touch-flip away from the newest measured-good
# record; -AllowTouchFlip is the owner asking for exactly that move.
if (-not $AllowTouchFlip) {
  $good = @()
  foreach ($c in @(Get-ChildItem -Path 'logs' -Filter 'touch-axis-*.json' -ErrorAction SilentlyContinue | Sort-Object LastWriteTime -Descending)) {
    $t = (Get-Content $c.FullName -Raw)
    if ($t -match '"state":"normal"' -and $t -match '"flip":"([0-9a-z]+)"') { $good += [pscustomobject]@{ flip = $Matches[1]; file = $c.Name } }
  }
  if ($good.Count) {
    $espFlip = ''
    if (Test-Path $rec) { $rt = Get-Content $rec -Raw; if ($rt -match 'piano-touch-flip=([0-9a-z]+)') { $espFlip = $Matches[1] } }
    if (-not $espFlip) { $espFlip = $(if (Test-Path $rec) { 'absent' } else { 'unknown (no build record beside the image: copy it back from the build host)' }) }
    if ($espFlip -ne $good[0].flip) {
      L ('touch-flip: FAIL-0c ' + $ESP + ' runs piano-touch-flip=' + $espFlip + ' but the newest measured-good axis verdict (' + $good[0].file + ') was taken under ' + $good[0].flip + '. The reversed Y has been flashed this way four times: re-measure the axis on the new set, or pass -AllowTouchFlip when moving the knob is the point of the round.')
      exit 9
    }
    L ('touch-flip: ' + $espFlip + ' as measured good in ' + $good[0].file)
  } else { L 'touch-flip: no measured-good axis verdict on this machine, so nothing to compare this image against' }
} else { L 'touch-flip: -AllowTouchFlip given, the configured value is not being compared' }
if ($FromAbl) {
  if (-not (Fb)) { L 'FAIL-0b -FromAbl but no fastboot device on the wire'; exit 8 }
  L 'phase 1/2 skipped (-FromAbl): already in ABL, so the markers already on Data are the ones read back in phase 4'
  foreach ($v in 'current-slot', 'slot-retry-count:a', 'slot-successful:a') { L ('pre ' + $v + ' = ' + ((Str (& $F -s $ID getvar $v 2>&1)) -replace ' Finished.*','')) }
} else {
  L 'phase 1: the board in macOS, the pre marker'
  if (-not (Wait-Board 300)) { L 'FAIL-1 board not reachable'; exit 1 }
  L ('pre boottime: ' + (Board 'sysctl -n kern.boottime'))
  L ('pre marker: ' + (Board ('mkdir -p /Users/piano/Piano-marks; printf "PIANO-' + $Tag + '-pre\n" > /Users/piano/Piano-marks/' + $Tag + '-pre.txt; sync; md5 -q /Users/piano/Piano-marks/' + $Tag + '-pre.txt')))
  L 'phase 2: into ABL over the console'
  & tooling\native\piano-console.ps1 -Port COM5 -Line 'reset fastboot' -WaitSeconds 5 -OutFile (Join-Path 'logs' ($Tag + '-door-com.log')) | Out-Null
  $ok = $false; $e = (Get-Date).AddSeconds(180); while ((Get-Date) -lt $e) { if (Fb) { $ok = $true; break }; Start-Sleep 3 }
  if (-not $ok) { L 'FAIL-2 no fastboot after the console reset'; exit 2 }
  foreach ($v in 'current-slot', 'slot-retry-count:a', 'slot-successful:a') { L ('pre ' + $v + ' = ' + ((Str (& $F -s $ID getvar $v 2>&1)) -replace ' Finished.*','')) }
}
# The maintenance image is the careful path: it reads the ESP back and checks the Data store before it writes. It needs
# ABL to boot a RAM image, and ABL refuses that while the retry budget is spent (docs/results-2026-12-06-the-abl-door-
# closes-on-a-timer-reset-and-everything-behind-it-reads-load-error.md), so a round that already has the door open can
# write through fastboot instead. The gates above have graded the bytes either way.
if ($ViaFastboot) {
  L 'phase 3: fastboot, ESP only'
  $span = 'out\persistent\' + $ESP.Replace('.img', '-espspan.img')
  & python tooling\k273\esp-span.py "out\persistent\$ESP" --out $span 2>&1 | ForEach-Object { L ('esp-span: ' + $_) }
  if ($LASTEXITCODE -ne 0) { L 'FAIL-3c the span does not fit the download buffer: write this image through the maintenance image'; exit 10 }
  L ('erase esp, then the raw span ' + $span)
  L (Str (& $F -s $ID erase esp 2>&1))
  L (Str (& $F -s $ID flash esp $span 2>&1))
  if ($LASTEXITCODE -ne 0) { L 'FAIL-3d the ESP write was refused'; exit 3 }
  # The maintenance session publishes the ledger after it reads an ESP back; this path has to say so itself, or the next
  # maint-session check stops on a ledger naming an older ESP (2026-12-11 02:14: ledger on ul220, panel on ul222).
  & python tooling\k273\publish-esp-ledger.py ("out\persistent\" + $ESP.Replace('.img', '.json')) --by ('esp-write-round -ViaFastboot at ' + (Get-Date -Format 'yyyy-MM-dd HH:mm')) 2>&1 | ForEach-Object { L ('ledger: ' + $_) }
  if ($LASTEXITCODE -ne 0) { L 'WARN: the ledger still names an older ESP, so a maintenance check will stop until it is published' }
} else {
L 'phase 3: maint-session, ESP only'
$R = (Get-Location).Path
$env:PIANO_V110 = "$R\out\inputs\v110"
$env:PIANO_UNIT_PROFILE = "$R\out\unit-profile\piano-7ccdd855-shim.json"
$env:PIANO_BACKUP_DIR = "$R\retained\backups"
# The permanent stock Android set that maint-session verifies before it touches the ESP lives beside the session sets on
# this machine, not under the reference machine's ~/Downloads path that common.BACKUP defaults to.
if (-not $env:PIANO_CRITICAL_BACKUP) { $env:PIANO_CRITICAL_BACKUP = "$R\retained\backups" }
$env:PIANO_PERSIST_OUT = "$R\out\persistent"
# The maintenance image answers on this unit's own /30, not on the reference unit's 192.168.88.2: prepared.json beside the
# prepared image says which device address the rewritten initramfs baked in (docs/persistent-boot.md, the per-unit table).
if (-not $env:PIANO_MAINT_HOST) {
  $MJ = 'out\persistent\maint\prepared.json'
  if (Test-Path $MJ) { $env:PIANO_MAINT_HOST = (Get-Content $MJ -Raw | ConvertFrom-Json).identity.device_ip }
}
if (-not $env:PIANO_MAINT_HOST) { $env:PIANO_MAINT_HOST = '192.168.88.2' }
L ('maint host ' + $env:PIANO_MAINT_HOST)
$env:PIANO_SERIAL = $ID
Open-Door 'before the maintenance image'
$MS = @("tooling\persist\maint-session.py", "--new-backup", "maint-boot", "map", "backup", "esp-final", "check", "maint-exit", "--esp", $ESP, "--esp-final", $ESP)
if ($Session) { $MS = @("--session", $Session) + $MS }
& python @MS *>> $LOG
L ('maint-session exit=' + $LASTEXITCODE)
if ($LASTEXITCODE -ne 0) { L 'FAIL-3 the write was refused or failed; nothing beyond the ESP was touched'; exit 3 }
}
$e = (Get-Date).AddSeconds(180); $ok = $false; while ((Get-Date) -lt $e) { if (Fb) { $ok = $true; break }; Start-Sleep 3 }
if (-not $ok) { L 'FAIL-3b not in ABL after maint-exit'; exit 7 }
foreach ($v in 'slot-retry-count:a', 'slot-successful:a') { L ('post ' + $v + ' = ' + ((Str (& $F -s $ID getvar $v 2>&1)) -replace ' Finished.*','')) }
# A spent retry budget makes ABL answer every load with Load Error - a RAM image, a partition, before a write or after
# one - and the round then reads as a broken image. fastboot --set-active=a writes A/B metadata only, and it is the
# repair the unit has needed since ul6: see results-2026-11-28-ul8-audio-level-8 and results-2026-12-06-the-abl-door.
Open-Door 'after the ESP write'
L 'phase 4: first boot on the new ESP, console captured'
# A resident capture holds the CDC ports and lets go only while logs\usb-console\.busy ages, and on 2026-12-08 it kept
# COM5 across a whole first boot: the round's own capture opened, wrote 0 bytes, and ul164's first boot has no console
# at all - no 0066 append line, no piano-rtc line, nothing to grade. A round that is about to capture takes the port by
# stopping the resident (tooling/native/chain-ul106.ps1 does the same) and puts it back when it is through.
foreach ($old in @(& Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" -EA SilentlyContinue | Where-Object { $_.CommandLine -match 'capture-com\.ps1' -and $_.CommandLine -match '-Resident' })) { Stop-Process -Id $old.ProcessId -Force -EA SilentlyContinue }
Start-Sleep 2
# COM6 and COM7 stay out of this capture (as the resident's own line at the end of the round already does): the round needs the
# root pipe on COM6 free for the whole first boot, because that is what board-address.ps1 asks to learn where en1 is now. A
# capture holding it is how ul173's round sat in phase 4 on 192.168.31.98 for 700 s with a working desktop behind it, and the
# kernel console the round is captured for is on COM5.
Start-Process 'C:\WINDOWS\System32\WindowsPowerShell\v1.0\powershell.exe' -ArgumentList '-NoProfile','-ExecutionPolicy','Bypass','-File','tooling\native\capture-com.ps1','-OutFile',"logs\usb-console\$Tag-first-com.log",'-Seconds','420','-ExcludePorts','COM6,COM7' -WindowStyle Hidden | Out-Null
Start-Sleep 3
& $F -s $ID reboot 2>&1 | Out-Null
if (-not (Wait-Board 700)) { L 'FAIL-4 board did not come back'; exit 4 }
L ('post boottime: ' + (Board 'sysctl -n kern.boottime'))
if ($FromAbl) {
  # Nothing wrote <Tag>-pre.txt: the round started in ABL, where no ssh session exists to write one, and claiming a
  # read-back of a marker that was never written would grade the Data volume on a file that does not exist (ul130 exited 1
  # on exactly that). The cross-boot read-back belongs to the restart legs; here the marker is written and simply named.
  L ('marker written after the boot, not read back across it: ' + (Board ('mkdir -p /Users/piano/Piano-marks; printf "PIANO-' + $Tag + '-post\n" > /Users/piano/Piano-marks/' + $Tag + '-post.txt; sync; md5 -q /Users/piano/Piano-marks/' + $Tag + '-post.txt')))
} else {
  L ('pre marker read back: ' + (Board ('md5 -q /Users/piano/Piano-marks/' + $Tag + '-pre.txt')))
}
# A hash proves the bytes that went out. Only the running kernel proves which ESP answered, so compare its argument
# line with the record that was just built: an inherited entry and a write that did not land look identical from here.
if (Test-Path $rec) {
  $liveFile = "logs\$Tag-live-args.txt"
  $argLines = @(((Board 'sysctl -n kern.bootargs') -join ' '))
  $mergedArgs = (((Board 'sysctl -n kern.piano_bootargs 2>/dev/null') -join ' ')).Trim()
  if ($mergedArgs) { $argLines += ('merged: ' + $mergedArgs) }
  Set-Content -Path $liveFile -Value $argLines
  & python tooling\k273\live-args-match.py $rec $liveFile 2>&1 | ForEach-Object { L ('live args: ' + $_) }
}
L 'phase 5: diagnostics'
if ($Diag -contains 'dpu-snapshot') { L ('dpu snapshot: ' + (Board 'sysctl -n machdep.piano_dpu_snapshot 2>&1 | head -45' -replace "`r?`n",' // ')) }
if ($Diag -contains 'shot') {
  # A shot taken while the panel is off reads the boot framebuffer, which is the same 89-90 kB black frame every time;
  # a fresh `caffeinate -u` wake is what makes the DPU flip window readable.
$shot = (Board 'cd /Users/Shared && rm -f q.png && caffeinate -u -t 8 >/dev/null 2>&1; sleep 1; /usr/local/bin/gop-shot /Users/Shared/q.png 2>&1; ls -l /Users/Shared/q.png')
    if ($shot -notmatch 'q.png') {
      # The panel is only readable between two flips, and a desktop that is animating (a login window, a video, a screensaver)
      # says so instead of lying: one retry, then the round records SHOT-SKIPPED and leaves the exit code to what it graded.
      Start-Sleep 6
      $shot = (Board 'cd /Users/Shared && rm -f q.png && /usr/local/bin/gop-shot /Users/Shared/q.png 2>&1; ls -l /Users/Shared/q.png')
    }
    if ($shot -match 'q.png') { L ('shot: ' + $shot) } else { L ('shot SHOT-SKIPPED (the scanout kept changing): ' + $shot) }
}
# the telemetry the chain expects between rounds: put the resident capture back
$null = Start-Process 'C:\WINDOWS\System32\WindowsPowerShell\v1.0\powershell.exe' -ArgumentList '-NoProfile','-ExecutionPolicy','Bypass','-File','tooling\native\capture-com.ps1','-Resident','-Supervised','-ExcludePorts','COM6,COM7' -WindowStyle Hidden
L 'done'

exit 0
