# Write one ESP image to the tablet and prove the boot that follows it, unattended: no key presses, no user step.
#   tooling/native/esp-write-round.ps1 -ESP ul26-shot.img -Expect 17fa24a1... -Tag ul26
# Phases: verify the local image -> write a marker in macOS -> COM5 'reset fastboot' into ABL -> maint-session ESP-only write
# -> console-captured first boot -> marker read back -> the diagnostics the caller asked for. -Board is the Wi-Fi address,
# because after `fastboot reboot` the link-local 169.254.80.2 stops answering for minutes (logs/../../docs/results-2026-11-29-the-install-set-is-ul25-quiet-*.md).
param([Parameter(Mandatory=$true)][string]$ESP,[Parameter(Mandatory=$true)][string]$Expect,[string]$Tag='ul',
      [string]$Board='192.168.31.98',[string[]]$Diag=@('dpu-snapshot','shot'),[switch]$FromAbl)
Set-Location (Join-Path $PSScriptRoot '..\..')
$LOG = "logs\$Tag-flash.log"
function L([string]$m) { Add-Content -Path $LOG -Value ((Get-Date -Format 'HH:mm:ss') + ' | ' + $m) }
$F = "out\pt33\platform-tools\fastboot.exe"; $ID = '7ccdd855'; $KEY = 'retained\backups\usb-dev-key\dev2'
function Str($b) { ($b | ForEach-Object { "$_" }) -join ' ' }
function Board($c) { Str (& ssh -n -p 2222 -i $KEY -o StrictHostKeyChecking=no -o UserKnownHostsFile=$env:TEMP\piano-known-hosts -o BatchMode=yes -o LogLevel=ERROR -o ConnectTimeout=10 -o ServerAliveInterval=5 -o ServerAliveCountMax=3 "root@$Board" $c 2>&1) }
function Fb() { (Str (& $F devices 2>&1)) -match $ID }
function Wait-Board([int]$lim) { $e = (Get-Date).AddSeconds($lim); $n = 0; while ((Get-Date) -lt $e) {
  # A silent ssh failure used to look exactly like a slow board: the round sat here for the whole budget and then said
  # only FAIL-1 board not reachable. Say what the board actually answered, every minute.
  $r = Board 'echo up'
  if ($r -match 'up') { return $true }
  if (($n % 6) -eq 0) { L ('wait-board: ' + $n + ' tries, the board said: ' + (($r -join ' ') -replace '[ ]+', ' ')) }
  $n++; Start-Sleep 10
 }; return $false }
function Sha([string]$p) { $h = [Security.Cryptography.SHA256]::Create(); $fs = [IO.File]::OpenRead($p); try { ([BitConverter]::ToString($h.ComputeHash($fs)) -replace '-','').ToLower() } finally { $fs.Dispose() } }
L ("phase 0: $ESP")
if (-not (Test-Path "out\persistent\$ESP")) { L "FAIL-0 $ESP missing"; exit 5 }
$got = Sha "out\persistent\$ESP"
L ("sha256 $ESP = $got")
if ($got -ne $Expect) { L "FAIL-0 sha mismatch, expected $Expect"; exit 6 }
$rec = 'out\persistent\' + $ESP.Replace('.img', '.json')
if (Test-Path $rec) {
  $d = (& python tooling\k273\check-daily-args.py $rec 2>&1)
  L ('daily-args: ' + (($d | Select-Object -Last 1)))
} else { L 'daily-args: no build record beside the image, not checked' }
if ($FromAbl) {
  if (-not (Fb)) { L 'FAIL-0b -FromAbl but no fastboot device on the wire'; exit 8 }
  L 'phase 1/2 skipped (-FromAbl): already in ABL, so the markers already on Data are the ones read back in phase 4'
  foreach ($v in 'current-slot', 'slot-retry-count:a', 'slot-successful:a') { L ('pre ' + $v + ' = ' + ((Str (& $F -s $ID getvar $v 2>&1)) -replace ' Finished.*','')) }
} else {
  L 'phase 1: the board in macOS, the pre marker'
  if (-not (Wait-Board 300)) { L 'FAIL-1 board not reachable'; exit 1 }
  L ('pre boottime: ' + (Board 'sysctl -n kern.boottime'))
  L ('pre marker: ' + (Board ('printf "PIANO-' + $Tag + '-pre\n" > /Users/piano/Desktop/' + $Tag + '-pre.txt; sync; md5 -q /Users/piano/Desktop/' + $Tag + '-pre.txt')))
  L 'phase 2: into ABL over the console'
  & tooling\native\piano-console.ps1 -Port COM5 -Line 'reset fastboot' -WaitSeconds 5 | Out-Null
  $ok = $false; $e = (Get-Date).AddSeconds(180); while ((Get-Date) -lt $e) { if (Fb) { $ok = $true; break }; Start-Sleep 3 }
  if (-not $ok) { L 'FAIL-2 no fastboot after the console reset'; exit 2 }
  foreach ($v in 'current-slot', 'slot-retry-count:a', 'slot-successful:a') { L ('pre ' + $v + ' = ' + ((Str (& $F -s $ID getvar $v 2>&1)) -replace ' Finished.*','')) }
}
L 'phase 3: maint-session, ESP only'
$R = (Get-Location).Path
$env:PIANO_V110 = "$R\out\inputs\v110"
$env:PIANO_UNIT_PROFILE = "$R\out\unit-profile\piano-7ccdd855-shim.json"
$env:PIANO_BACKUP_DIR = "$R\retained\backups"
$env:PIANO_PERSIST_OUT = "$R\out\persistent"
$env:PIANO_MAINT_HOST = '192.168.88.2'
$env:PIANO_SERIAL = $ID
& python tooling\persist\maint-session.py --new-backup maint-boot map backup esp-final check maint-exit --esp $ESP --esp-final $ESP *>> $LOG
L ('maint-session exit=' + $LASTEXITCODE)
if ($LASTEXITCODE -ne 0) { L 'FAIL-3 the write was refused or failed; nothing beyond the ESP was touched'; exit 3 }
$e = (Get-Date).AddSeconds(180); $ok = $false; while ((Get-Date) -lt $e) { if (Fb) { $ok = $true; break }; Start-Sleep 3 }
if (-not $ok) { L 'FAIL-3b not in ABL after maint-exit'; exit 7 }
foreach ($v in 'slot-retry-count:a', 'slot-successful:a') { L ('post ' + $v + ' = ' + ((Str (& $F -s $ID getvar $v 2>&1)) -replace ' Finished.*','')) }
L 'phase 4: first boot on the new ESP, console captured'
Start-Process 'C:\WINDOWS\System32\WindowsPowerShell\v1.0\powershell.exe' -ArgumentList '-NoProfile','-ExecutionPolicy','Bypass','-File','tooling\native\capture-com.ps1','-OutFile',"logs\usb-console\$Tag-first-com.log",'-Seconds','420' -WindowStyle Hidden | Out-Null
Start-Sleep 3
& $F -s $ID reboot 2>&1 | Out-Null
if (-not (Wait-Board 700)) { L 'FAIL-4 board did not come back'; exit 4 }
L ('post boottime: ' + (Board 'sysctl -n kern.boottime'))
L ('pre marker read back: ' + (Board ('md5 -q /Users/piano/Desktop/' + $Tag + '-pre.txt')))
L 'phase 5: diagnostics'
if ($Diag -contains 'dpu-snapshot') { L ('dpu snapshot: ' + (Board 'sysctl -n machdep.piano_dpu_snapshot 2>&1 | head -30' -replace "`r?`n",' // ')) }
if ($Diag -contains 'shot') {
  # A shot taken while the panel is off reads the boot framebuffer, which is the same 89-90 kB black frame every time;
  # a fresh `caffeinate -u` wake is what makes the DPU flip window readable.
  L ('shot: ' + (Board 'cd /Users/Shared && rm -f q.png && caffeinate -u -t 8 >/dev/null 2>&1; sleep 1; /usr/local/bin/gop-shot /Users/Shared/q.png 2>&1; ls -l /Users/Shared/q.png'))
}
L 'done'
