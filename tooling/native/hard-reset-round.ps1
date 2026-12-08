# One unattended hard-reset round on the installed set: marker, optional mid-write, a reset that syncs nothing, wait
# for the same macOS to come back, read every marker written so far. No key presses, no questions.
# What "hard" means here, stated plainly: the console `reset` runs PEHaltRestart then PSCI SYSTEM_RESET with no sync and
# no unmount (docs/halt.md:112), so the file systems come down mid-write exactly as on a power loss - but the CPU that dies
# is the one that asked for it. The silicon-level case, where nothing runs, is the watchdog bite, and that is armed by the
# boot arg piano-boot-guard-ping=0 (docs/boot-guard.md:102, the G1 row at :168): the published watchdog sysctls are the
# read-only machdep.piano_boot_guard and machdep.piano_bootflag, so there is no runtime switch to pull. A bite lands in ABL
# fastboot about 32 s after XNU starts, which this round already handles; what is missing is one boot whose args ask for it.
# Until that image exists the round proves recovery from an unsynced reset, and nothing more.
#   tooling/native/hard-reset-round.ps1 -Marker ul29-hard1 -Board 192.168.31.98
#   ... -Dirty keeps a writer on the Data volume busy across the reset, which is the case that loses data if
#       the store is not resumable, so the round also compares the writer's line count against what survived.
param([Parameter(Mandatory=$true)][string]$Marker,[string]$Board='192.168.31.98',[int]$SshPort=2222,
      [string]$Port='COM5',[switch]$Dirty,[string[]]$Expect=@(),[int]$BackSeconds=1200)
$ErrorActionPreference='Continue'
$D = Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
$LOG = Join-Path $D ("logs\" + $Marker + "-hard.log")
function L([string]$m){ Add-Content -Path $LOG -Encoding ascii -Value ((Get-Date -Format 'HH:mm:ss') + ' | ' + $m) }
$K = Join-Path $D 'retained\backups\usb-dev-key\dev2'
$KH = Join-Path $env:TEMP 'piano-known-hosts'   # every other round uses this file; the repo-root one carried an old host key, so ssh refused the board from inside this leg only (ul48i-hard1: 03:15:52 WARNING: REMOTE HOST IDENTIFICATION HAS CHANGED)
$SSH = @('-i',$K,'-p',"$SshPort",'-o','StrictHostKeyChecking=no',"-o","UserKnownHostsFile=$KH",'-o','BatchMode=yes','-o','ConnectTimeout=8',"root@$Board")
function SH([string]$c){ return ((& ssh @SSH $c 2>&1 | Out-String).Trim()) }
# The A/B trap: ABL spends one slot-retry-count:a per boot attempt and nothing on the macOS side ever marks the slot
# successful, so a hard reset that lands badly can leave the slot unbootable and the board sitting in fastboot (this is what
# stopped ul29-hard2). A round that cannot find macOS again checks for that and refreshes the slot instead of failing.
$F = Join-Path $D 'out\pt33\platform-tools\fastboot.exe'
$SER = '7ccdd855'
function SlotGet([string]$v) { ((((& $F -s $SER getvar $v 2>&1) | Out-String) -split "`r?`n") | Where-Object { $_ -match ':' } | Select-Object -First 1).Trim() }
function Alive(){ if(-not (Test-NetConnection -ComputerName $Board -Port $SshPort -InformationLevel Quiet -WarningAction SilentlyContinue)){ return $false }; return ((SH 'echo PONG') -match 'PONG') }
L ("round $Marker dirty=$Dirty board=$Board")
# The Wi-Fi address is the round's starting guess, not a fact: this unit answers on the USB link-local address whenever the
# access point gives its client no route the bench can reach (192.168.31.98 answered from the Mac and not from this host on
# 2026-12-08), and that address moves on every boot, so a dead guess is asked for a live one rather than failed on.
function Ask-Addr { ((& powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $PSScriptRoot 'board-address.ps1') -Address 2>&1 | ForEach-Object { "$_" }) | Where-Object { $_ -match '^\s*\d+\.\d+\.\d+\.\d+\s*$' } | Select-Object -First 1).Trim() }
if (-not (Alive)) {
  $live = Ask-Addr
  if ($live -and $live -ne $Board) {
    L ("board: " + $Board + " does not answer, the live address is " + $live)
    $Board = $live
    $SSH = @('-i',$K,'-p',"$SshPort",'-o','StrictHostKeyChecking=no',"-o","UserKnownHostsFile=$KH",'-o','BatchMode=yes','-o','ConnectTimeout=8',"root@$Board")
  }
}
if(-not (Alive)){ L 'FAIL-0 no macOS shell before the reset'
  # Whether the shell is away because macOS is slow or because the bench lost the cable and the serial port changes what
  # the next leg should do, so record it instead of leaving the round at one word.
  L (& (Join-Path $D 'tooling\native\host-view.ps1') -Fastboot $F -Port $Port -Board $Board -SshPort $SshPort); exit 1 }
$pre = "PIANO-$Marker"
L ('pre: ' + (SH ("printf '" + $pre + " %s\n' `$(date +%s) > /Users/piano/Desktop/" + $Marker + ".txt; sync; md5 -q /Users/piano/Desktop/" + $Marker + ".txt; sysctl -n kern.boottime")))
if($Dirty){
  # A writer that never stops: the reset lands mid-write, so the file's tail is the store's resume proof.
  L ('writer: ' + (SH 'rm -f /private/var/tmp/dirty.txt; (i=0; while :; do i=$((i+1)); echo "line $i $(date +%s)" >> /private/var/tmp/dirty.txt; done) >/dev/null 2>&1 & echo started'))
  Start-Sleep 20
  L ('writer lines before reset: ' + (SH 'wc -l < /private/var/tmp/dirty.txt'))
}
L 'reset: COM5'
& (Join-Path $D 'tooling\native\piano-console.ps1') -Port $Port -Line 'reset' -WaitSeconds 5 | Out-Null
$down = $null
for($i=0; $i -lt 40; $i++){ Start-Sleep 5; if(-not (Alive)){ $down = Get-Date; L ("gone after " + (($i+1)*5) + " s -> reset seen"); break } }
if(-not $down){ L 'FAIL-2 the board never went down'; exit 2 }
$back = $false
for($i=0; $i -lt [int]($BackSeconds/20); $i++){ Start-Sleep 20; if(Alive){ $back=$true; L ("macOS back " + [int]((Get-Date)-$down).TotalSeconds + " s after the reset"); break } }
if(-not $back){
  $inbox = (((& $F devices 2>&1) | Out-String) -match $SER)
  if($inbox){
    L ('slot: refreshing because no macOS came back; pre ' + (SlotGet 'slot-retry-count:a') + ' / ' + (SlotGet 'slot-unbootable:a'))
    ((& $F -s $SER --set-active=a 2>&1) | Out-String) -split "`r?`n" | Where-Object { $_.Trim() } | ForEach-Object { L ('slot: ' + $_.Trim()) }
    L ('slot: post ' + (SlotGet 'slot-retry-count:a') + ' / ' + (SlotGet 'slot-unbootable:a'))
    (& $F -s $SER reboot 2>&1) | Out-Null
    for($i=0; $i -lt 15; $i++){ Start-Sleep 20; if(Alive){ $back=$true; L ('macOS back after the slot refresh, ' + [int]((Get-Date)-$down).TotalSeconds + ' s after the reset'); break } }
  }
}
if(-not $back){ L 'FAIL-3 no macOS after the reset'; exit 3 }
L ('post: ' + (SH 'sysctl -n kern.boottime machdep.piano_boot_guard; uptime'))
L ('restart reason: ' + (SH 'sysctl -n machdep.piano_bootflag 2>/dev/null | head -1'))
$check = "cd /Users/piano/Desktop; for f in *.txt; do printf '%s %s\n' `$f `$(md5 -q `$f); done"
L ('markers: ' + ((SH $check) -replace "`r?`n",'; '))
if($Dirty){ L ('writer after reset: ' + (SH 'wc -l < /private/var/tmp/dirty.txt; tail -1 /private/var/tmp/dirty.txt')) }
foreach($e in $Expect){
  $pair = $e.Split('='); $want = (SH ("md5 -q /Users/piano/Desktop/" + $pair[0]))
  if($want -eq $pair[1]){ L ("intact " + $pair[0]) } else { L ("MISMATCH " + $pair[0] + " got=" + $want + " want=" + $pair[1]); exit 4 }
}
L 'DONE-HARDRESET'

