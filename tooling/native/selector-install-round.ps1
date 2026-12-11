# Put a combined (selector) boot_a and its switcher ESP on the tablet and prove the boot that follows, unattended.
#   tooling/native/selector-install-round.ps1 -BootImage boot-a-combined-ul18-sealed.img -BootExpect 624535ff... `
#                                          -ESP ul42-switch.img -EspExpect d44cb9c2... -Tag ul42
# Phases: verify both local images -> write a marker in macOS and flush the Data store -> COM5 'reset fastboot' into ABL
# -> maint-session (boot-a + esp-final, verified NAS backup first) -> first boot off the new pair, console captured
# -> marker read back, `machdep.piano_bootflag` and the guard verdict. Nothing here presses a key on the tablet.
param([Parameter(Mandatory=$true)][string]$BootImage,[Parameter(Mandatory=$true)][string]$BootExpect,
      [Parameter(Mandatory=$true)][string]$ESP,[Parameter(Mandatory=$true)][string]$EspExpect,
      [string]$Tag='ul', [string]$Board='192.168.31.98', [string]$Port='COM5', [switch]$FromAbl,
      [string]$R1Boot='', [string]$R1Esp='')
. (Join-Path $PSScriptRoot 'board-up.ps1')
Set-Location (Join-Path $PSScriptRoot '..\..')
. (Join-Path $PSScriptRoot 'sha256.ps1')
$LOG = "logs\$Tag-flash.log"
function L([string]$m) { Add-Content -Path $LOG -Value ((Get-Date -Format 'HH:mm:ss') + ' | ' + $m) }
$F = "out\pt33\platform-tools\fastboot.exe"; $ID = '7ccdd855'; $KEY = 'retained\backups\usb-dev-key\dev2'
function Str($b) { ($b | ForEach-Object { "$_" }) -join ' ' }
function Board($c) { Str (& ssh -n -p 2222 -i $KEY -o StrictHostKeyChecking=no -o UserKnownHostsFile=$env:TEMP\piano-known-hosts -o BatchMode=yes -o LogLevel=ERROR -o ConnectTimeout=12 root@$Board $c 2>&1) }
function Fb() { (Str (& $F devices 2>&1)) -match $ID }
function Wait-Board([int]$lim) { $e = (Get-Date).AddSeconds($lim); while ((Get-Date) -lt $e) { if ((Board $script:UpMarkerAsk) -match $script:UpPattern) { return $true }; Start-Sleep 4 } ; return $false }
function InAbl([int]$lim) { $e = (Get-Date).AddSeconds($lim); while ((Get-Date) -lt $e) { if (Fb) { return $true }; Start-Sleep 3 } ; return $false }
function Slots([string]$when) { foreach ($v in 'current-slot', 'slot-retry-count:a', 'slot-successful:a', 'slot-unbootable:a') { L ($when + ' ' + $v + ' = ' + ((Str (& $F -s $ID getvar $v 2>&1)) -replace ' Finished.*','')) } }

L ("phase 0: boot_a " + $BootImage + " + ESP " + $ESP)
foreach ($one in @(@($BootImage, $BootExpect), @($ESP, $EspExpect))) {
  $p = 'out\persistent\' + $one[0]
  if (-not (Test-Path $p)) { L ('FAIL-0 ' + $one[0] + ' missing'); exit 5 }
  $got = Get-Sha256Lower -Path $p
  L ('sha256 ' + $one[0] + ' = ' + $got)
  if ($got -ne $one[1].ToLower()) { L ('FAIL-0 sha mismatch on ' + $one[0] + ', expected ' + $one[1]); exit 6 }
}
$rec = 'out\persistent\' + $ESP.Replace('.img', '.json')
if (Test-Path $rec) { L ('daily-args: ' + ((& python tooling\k273\check-daily-args.py $rec 2>&1) | Select-Object -Last 1)) } else { L 'daily-args: no build record beside the ESP, not checked' }

if ($FromAbl) {
  L 'phase 1/2 skipped (-FromAbl): the tablet is already in ABL, so the marker already on Data is the one read back in phase 4'
  if (-not (Fb)) { L 'FAIL-0b -FromAbl but no fastboot device on the wire'; exit 8 }
} else {
L 'phase 1: the board in macOS, the pre marker, the store flushed'
if (-not (Wait-Board 300)) { L 'FAIL-1 board not reachable'; exit 1 }
L ('pre boottime: ' + (Board 'sysctl -n kern.boottime'))
L ('pre marker: ' + (Board ('mkdir -p /Users/piano/Piano-marks; printf "PIANO-' + $Tag + '-pre\n" > /Users/piano/Piano-marks/' + $Tag + '-pre.txt; sync; md5 -q /Users/piano/Piano-marks/' + $Tag + '-pre.txt')))
$clean = $false
for ($i = 1; $i -le 6; $i++) {
  $r = Str (& ssh -n -p 2222 -i $KEY -o StrictHostKeyChecking=no -o UserKnownHostsFile=$env:TEMP\piano-known-hosts -o BatchMode=yes -o LogLevel=ERROR -o ConnectTimeout=10 root@$Board 'sync; sysctl -n machdep.piano_data_io 2>&1 | tr -s "\n" " "' 2>&1)
  $dirtyNow = ([regex]::Match(($r -replace '\s+', ' '), 'dirty=(\d+)')).Groups[1].Value
  L ('flush try ' + $i + ': dirty=' + $(if ($dirtyNow) { $dirtyNow } else { '?' }))
  if ($dirtyNow -eq '0') { $clean = $true; break }
  Start-Sleep 8
}
if (-not $clean) { L 'WARN: the store still reports dirty pages, the reset goes anyway and phase 4 says whether the marker survived' }

L 'phase 2: into ABL over the console'
& tooling\native\piano-console.ps1 -Port $Port -Line 'reset fastboot' -WaitSeconds 14 -OutFile "logs\$Tag-reset-console.txt" *>$null
if (-not (InAbl 180)) { L 'FAIL-2 no fastboot after the console reset'; exit 2 }
}
Slots 'pre'

L 'phase 3: maint-session, boot_a and ESP together (the verified backup set of this session is reused, so a stopped round does not export 1.5 GB twice)'
$R = (Get-Location).Path
$env:PIANO_V110 = "$R\out\inputs\v110"
$env:PIANO_UNIT_PROFILE = "$R\out\unit-profile\piano-7ccdd855-shim.json"
$env:PIANO_BACKUP_DIR = "$R\retained\backups"
$env:PIANO_PERSIST_OUT = "$R\out\persistent"
$env:PIANO_MAINT_HOST = '192.168.88.2'
$env:PIANO_SERIAL = $ID
# --selector-r1 attests the write-free selector R1 pass this session saw: `fastboot boot` of the signed combined
# image handing the boot to the UEFI payload, macOS coming up, machdep.piano_bootflag read back at 0.
$r1 = if ($R1Boot -and $R1Esp) { @('--selector-r1', $R1Boot, $R1Esp) } else { @() }
$steps = if ($FromAbl) { @('abl-check', 'maint-boot', 'map', 'backup', 'boot-a', 'esp-final', 'check', 'maint-exit') } else { @('maint-boot', 'map', 'backup', 'boot-a', 'esp-final', 'check', 'maint-exit') }
& python tooling\persist\maint-session.py @steps --boot-image $BootImage --esp $ESP --esp-final $ESP @r1 2>&1 | Out-File -FilePath "logs\$Tag-maint.log" -Append -Encoding ascii
L ('maint-session output: logs\' + $Tag + '-maint.log')
L ('maint-session exit=' + $LASTEXITCODE)
if ($LASTEXITCODE -ne 0) { L 'FAIL-3 the write was refused or failed; rollback is maint-session.py rollback boot-a / rollback esp-final'; exit 3 }
if (-not (InAbl 180)) { L 'FAIL-3b not in ABL after maint-exit'; exit 7 }
Slots 'post'

L 'phase 4: first boot off the new pair, console captured'
Start-Process 'C:\WINDOWS\System32\WindowsPowerShell\v1.0\powershell.exe' -ArgumentList '-NoProfile','-ExecutionPolicy','Bypass','-File','tooling\native\capture-com.ps1','-OutFile',"logs\$Tag-first-boot-com.log",'-Seconds','420' -WindowStyle Hidden | Out-Null
Start-Sleep 3
& $F -s $ID reboot 2>&1 | Out-Null
if (-not (Wait-Board 700)) { L 'FAIL-4 board did not come back'; exit 4 }
L ('post boottime: ' + (Board 'sysctl -n kern.boottime'))
L ('pre marker read back: ' + (Board ('md5 -q /Users/piano/Piano-marks/' + $Tag + '-pre.txt')))
L ('bootflag: ' + (Board 'sysctl -n machdep.piano_bootflag 2>&1'))
L ('guard: ' + (Board 'sysctl -n machdep.piano_boot_guard 2>&1'))
# The flip the driver actually applied is on the console (PianoTouch: ... orientation: flip X n, Y n); the boot-arg tail is not
# visible at the DeviceTree layer, so a count over ioreg there answered 0 for a correctly configured unit.
$_fl = Get-ChildItem "logs\*-com.log" -ErrorAction SilentlyContinue | Sort-Object LastWriteTime -Descending | Select-Object -First 1
$_fp = if ($_fl) { (Select-String -Path $_fl.FullName -Pattern 'orientation: flip X' | Select-Object -Last 1).Line } else { $null }
L ('touch flip: ' + $(if ($_fp) { $_fp.Trim() } elseif ($_fl) { 'no orientation line in ' + $_fl.Name } else { 'no console capture to read it from' }))
L 'done'
