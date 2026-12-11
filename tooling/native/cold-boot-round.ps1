# One unattended cold-boot round on the installed daily set: marker, reboot, own console capture, read-back.
#   tooling/native/cold-boot-round.ps1 -Marker ul14-cold2 -Mode shutdown -Name ul14-cold2
# Modes: shutdown (ssh /sbin/shutdown -r +1), shell (the same line typed at the user-pipe root shell, so sshd is not the one
# being torn down while it asks), detached (the same request handed to launchd with launchctl submit, so the requester
# is not inside the session sshd is tearing down), console (COM5 line 'reset'), abl (COM5 'reset fastboot', then fastboot reboot).
# Nothing here waits for a person: the console trigger needs COM5 free, so it fires before the capture opens the ports.
# -Board pins the address; left empty the round asks find-tablet.py each time it cannot connect, because the address comes from
# the router's DHCP and moves, and because after `fastboot reboot` the link-local 169.254.80.2 stops answering for minutes while
# the Wi-Fi one keeps working. -SshPort is the root SSH port (2222 on the daily set, 22 on a plain macOS install).
param([Parameter(Mandatory=$true)][string]$Marker,[Parameter(Mandatory=$true)][string]$Name,
      [ValidateSet('shutdown','detached','shell','console','abl','door')][string]$Mode='shutdown',[int]$CaptureSeconds=900,[int]$DoorWait=1500,
      [string]$Port='COM5',[string]$Serial='7ccdd855',[int]$ParkWait=960,[string]$Board='',[int]$SshPort=2222,[int]$HealthySeconds=900,[switch]$Quiet)
$ErrorActionPreference='Continue'
$D = Split-Path (Split-Path $PSScriptRoot -Parent) -Parent   # tooling/native -> repo root
. (Join-Path $D 'tooling\native\restart-evidence.ps1')
$find = Join-Path $D 'tooling\native\find-tablet.py'
$dev = $Board
function FindBoard {
  if ($Board) { return $Board }
  $seen = ''
  for ($i = 1; $i -le 6; $i++) {
    $seen = ((& D:\python3\python.exe $find 2>$null) | Out-String).Trim()
    if ($seen) { return (($seen -split "`r?`n")[0]).Trim() }
    Start-Sleep -Seconds 10
  }
  Write-Host ('find: nothing answered the root pipe or the subnet in 6 tries')
  return ''
}
$key = 'E:\project\UniXNU-xiaomipad8pro\retained\backups\usb-dev-key\dev2'
$log = Join-Path $D "logs\usb-console\$Name-com.log"
$fastboot = Join-Path $D 'out\pt33\platform-tools\fastboot.exe'
# The A/B bookkeeping is a trap for unattended rounds: ABL spends one slot-retry-count:a on every boot attempt and only an
# Android boot ever marks the slot successful, so each macOS boot costs one retry. At zero ABL marks slot A unbootable and the
# tablet waits in fastboot until a host touches it, which is what stopped the ul29 second hard reset and the ul30 cold2 round.
# `fastboot --set-active=a` puts the count back to 7 and clears unbootable without writing any partition, so a round that finds
# the tablet stuck in ABL refreshes the slot and reboots instead of leaving it there.
function SlotGet([string]$v) { ((((& $fastboot -s $Serial getvar $v 2>&1) | Out-String) -split "`r?`n") | Where-Object { $_ -match ":" } | Select-Object -First 1).Trim() }
function Refresh-Slot([string]$why) {
  "slot: refreshing because $why; pre $(SlotGet "slot-retry-count:a") / $(SlotGet "slot-unbootable:a")"
  ((& $fastboot -s $Serial --set-active=a 2>&1) | Out-String) -split "`r?`n" | Where-Object { $_.Trim() } | ForEach-Object { "slot: $($_.Trim())" }
  "slot: post $(SlotGet "slot-retry-count:a") / $(SlotGet "slot-unbootable:a")"
}
# The round's own verdict has to survive the terminal it was typed in: acceptance-summary.ps1 reads
# logs\*<prefix>*.log for `### round <name> PASS`, and until now this script only printed, so a cold boot that passed
# left nothing behind and the ledger kept reading it as missing. One transcript per round, named after the round.
$record = Join-Path $D ('logs\' + $Name + '.log')
"record: $Name transcript at $record, started $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') (mode $Mode, board $dev)"
try { Start-Transcript -Path $record -Force | Out-Null } catch { "record: transcript refused, the ledger will not see this round: $_" }

$swaps = 0
function SshRemote([string]$cmd,[int]$tries=1,[int]$waitS=12){
  for($i=1;$i -le $tries;$i++){
    $out = & ssh -n -p $SshPort -i $key -o StrictHostKeyChecking=no -o UserKnownHostsFile=$env:TEMP\piano-known-hosts -o BatchMode=yes -o LogLevel=ERROR -o ConnectTimeout=$waitS -o ServerAliveInterval=5 -o ServerAliveCountMax=3 "root@$dev" $cmd 2>&1 | Out-String
    if($out -notmatch 'refused|timed out|No route|closed|Could not resolve'){ return @{ok=$true;text=$out} }
    $fresh = FindBoard                      # the address moves across a reboot: re-ask instead of hammering the old one
    if ($fresh -and $fresh -ne $dev -and $swaps -lt 2) { $script:dev = $fresh; $script:swaps = $swaps + 1; $i = $i - 1; Write-Host ("board: following it to $dev") }
    if($i -lt $tries){ Start-Sleep -Seconds 25 }
  }
  return @{ok=$false;text=$out}
}
function StartCapture([int]$seconds){
  New-Item -ItemType Directory -Force -Path (Split-Path $log) | Out-Null
  if(Test-Path $log){ Remove-Item $log -Force }
  # COM5 is what this round grades; COM6 is the root pipe that tooling/native/find-tablet.py reads the new link-local address
  # from after the reset. A capture that opens all three holds the pipe for its own -Seconds window, and the round then cannot
  # find the board it just rebooted: ul182acc-cold1 (2026-12-08 16:55) booted healthy - the same capture proves it at line 8051 -
  # and still failed as "no ssh read-back", because every address lookup got silence from the port it already owned.
  return Start-Process powershell.exe -WindowStyle Hidden -PassThru -ArgumentList '-NoProfile','-ExecutionPolicy','Bypass','-File',
    (Join-Path $D 'tooling\native\capture-com.ps1'),'-OutFile',$log,'-Seconds',$seconds,'-ExcludePorts','COM6,COM7'
}
function StopCapture($p){ if($p -and -not $p.HasExited){ Stop-Process -Id $p.Id -Force -ErrorAction SilentlyContinue }; Start-Sleep -Seconds 2 }
$found = FindBoard
if (-not $found) { "no tablet on the LAN (find-tablet.py, port $SshPort) and no -Board given"; exit 1 }
$dev = $found
"board: $dev ssh port $SshPort"

"### round $Name mode=$Mode host=$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')"
# Never trigger the reboot inside the boot guard's healthy window: a shutdown before the guard marks this boot healthy is an
# unverified boot, and the guard answers that by dropping the entry into ABL (ul36-cold1: the shutdown landed 5 s before the
# healthy line, and the board came back only through the slot refresh and the ABL rescue). The round is unattended, so wait it out.
$bt = SshRemote "sysctl -n kern.boottime" 1 8
if ($bt.ok) {
  $bs0 = [regex]::Match($bt.text, 'sec = (\d+)').Groups[1].Value
  if ($bs0) {
    $left = 200 - ([DateTimeOffset]::Now.ToUnixTimeSeconds() - [int64]$bs0)
    if ($left -gt 0) { "guard window: $left s of the 200 s healthy window left on this boot, waiting it out"; Start-Sleep -Seconds ([int]$left + 5) }
  }
}
$m = SshRemote "mkdir -p /Users/piano/Piano-marks; printf 'PIANO-$Marker-20261128 host=WIN01\n' > /Users/piano/Piano-marks/$Marker.txt; sync; md5 /Users/piano/Piano-marks/$Marker.txt; date '+%F %T'; sysctl kern.boottime; uptime; date +%s"
if(-not $m.ok){ "MARKER FAILED: $($m.text.Trim())"; exit 1 }
"M wrote: $($m.text.Trim() -replace '\s+',' ')"
# What the round has to see again to call itself a pass: the marker's md5, and the board's own clock at the moment
# of the trigger (it survives the reboot, so a kern.boottime later than it proves the boot being read back is a new one).
$want = [regex]::Match($m.text,'= ([0-9a-fA-F]{32})').Groups[1].Value
$preEpoch = [int64]([regex]::Match($m.text,'(\d{10})\s*$').Groups[1].Value)
"verdict inputs: want=$want pre-boot epoch=$preEpoch"
# -Quiet is the stall fix attempt, not a convenience. ul113acc-cold1 (2026-12-05 02:15) timed its userspace teardown at
# 71007 ms, launchd then forced reboot(2) with opts 0, and the board parked alive without userspace: the teardown is what
# has to come back inside the stall window, so a quiet round asks the user session to leave before the restart is asked
# of it. The apps die either way - shutdown would have taken them sixty seconds later - and what buying is the clean path
# through launchd, which is the only path that ends in a real reset.
# The capture has to be running before the restart is asked of the board. Started after the trigger, the shutdown or
# reset line lands in the log that the previous leg owns, so Grade-Restart finds no trigger at all and the round grades
# itself NOT-STARTED while the board really did reboot (cold1 on 2026-12-05 17:13: this capture and the reset began in
# the same second, and the verdict was a false negative).
$capture = StartCapture $CaptureSeconds
"capture pid=$($capture.Id) -> $log $(Get-Date -Format HH:mm:ss)"
# The capture has to own COM5 before the trigger is asked of the board: the port has one owner, and between rounds the
# resident capture holds it. ul224-cold1 (2026-12-11 03:10) started its capture, never got the port off that resident, and
# the reset landed while its own log was still printing open failed - a board back in twenty seconds graded NOT-STARTED,
# because nothing in front of the trigger had been recorded. So wait for the marker this capture writes to advertise a port
# it really opened, and refuse to trigger rather than grade a blind window.
$mark = Join-Path (Split-Path $log) '.busy'
$opened = $false
$until = (Get-Date).AddSeconds(90)
while ((Get-Date) -lt $until) {
  $line = ''
  if (Test-Path $mark) { $line = (@((Get-Content $mark -TotalCount 1 -ErrorAction SilentlyContinue)) | Select-Object -First 1) + '' }
  if ($line -match ('^' + $capture.Id + ' ') -and $line -match 'ports=([1-9])') { $opened = $true; break }
  if ($capture.HasExited) { break }
  Start-Sleep -Seconds 2
}
if (-not $opened) {
  'capture: COM5 never came open within 90 s, so this capture holds nothing and the trigger is not asked of the board'
  StopCapture $capture
  exit 4
}
if (-not $opened) {
  'capture: COM5 never came open within 90 s, so the capture holds nothing and the trigger is not asked of the board'
  StopCapture $capture
  exit 4
}
# What the console answered the trigger with, kept in its own file: the capture owns $log and would write straight over
# anything appended there, and the capture is off the port while piano-console.ps1 holds it.
$trigger = Join-Path (Split-Path $log) (($Name -replace '[^A-Za-z0-9._-]', '-') + '-trigger.txt')
if(Test-Path $trigger){ Remove-Item $trigger -Force }
if ($Quiet) {
  $q = SshRemote 'pkill -TERM -u piano' 1 12
  "quiet: the user session was asked to leave, answer was: $(($q.text -replace '\s+',' ').Trim())"
  Start-Sleep -Seconds 12
}
switch($Mode){
  'detached' {
    # Ask launchd itself to run the shutdown, so the requester is not a descendant of the sshd that shutdown goes on to kill:
    # an ssh-issued /sbin/shutdown -r +1 has now stalled twice (ul2 on 2026-11-28 and ul113acc-cold1 tonight, both stopped at
    # WAITING_ON_COALITIONS), and a stalled teardown is what ends in the opts-0 reboot(2) that parks the board. The label
    # carries the round name because a label that is already registered makes submit fail while doing nothing at all.
    $label = 'com.unixnu.restart.' + (($Name -replace '[^A-Za-z0-9._-]', '-') -replace '^-+', '')
    $d = SshRemote ('launchctl submit -l ' + $label + ' -- /sbin/shutdown -r +1 round-' + $Name)
    "detached: submitted $label, answer was: $(($d.text -replace '\s+',' ').Trim())"
    $p2 = SshRemote ('launchctl list ' + $label + ' 2>&1 | tail -2')
    "detached: launchd says $(($p2.text -replace '\s+',' ').Trim())"
  }
  'shell'   {
    # The root shell is the user pipe (/dev/pianousb, port 1), and piano-shell.ps1 finds it and refuses to speak to the
    # kernel monitor. This mode used the round's COM5 through piano-console.ps1, which is that monitor: m1212c3 (2026-12-12
    # 02:33:06) typed /sbin/shutdown at a port whose command table is log/live/usb/spmi/ioreg, nothing happened, and the
    # round then sat out its healthy window waiting for a boot nobody had asked for. The pipe answers only with
    # piano-usb-shell=1, and the reply it gives is written to $trigger so the restart evidence includes it.
    $asked = ((& (Join-Path $D 'tooling\native\piano-shell.ps1') -Command ('/sbin/shutdown -r +1 round-' + $Name) -WaitSeconds 12 -OutFile $trigger 2>&1) | Out-String) -replace '\s+', ' '
    "console shell asked for the restart at $(Get-Date -Format HH:mm:ss): " + $asked.Trim()
  }
  'console' { & (Join-Path $D 'tooling\native\piano-console.ps1') -Port $Port -Line 'reset' -WaitSeconds 3 -OutFile $trigger | Out-Null; "console reset sent $(Get-Date -Format HH:mm:ss)" }
  'abl'     { & (Join-Path $D 'tooling\native\piano-console.ps1') -Port $Port -Line 'reset fastboot' -WaitSeconds 25 -OutFile $trigger | Out-Null; "ABL requested $(Get-Date -Format HH:mm:ss)" }
  'door'    { "door: nothing asked of the board; the guard's own bite is the trigger, waiting up to $DoorWait s" }
  default   { $r = SshRemote '/sbin/shutdown -r +1'; "shutdown: $($r.text.Trim() -replace '\s+',' ')" }
}
# The capture is already running: it was started before the trigger, which is the whole point.
if($Mode -in @('abl','door')){
  # In door mode the wait is the point: the guard owns the watchdog for the whole boot, so the arrival in ABL comes when the
  # bite comes, and the round measures how long that is instead of asking for a reset the reason byte cannot carry.
  if ($Mode -eq 'door') {
    # The door is only real while someone else owns the watchdog. A boot whose guard reached healthy pings the 32 s bite every
    # 10 s by itself, so nothing ends it: ul141acc-cold2 (2026-12-06 22:27) waited the whole -DoorWait for a bite that cannot
    # come, because the installed set boots healthy. Read the state line and say so at once instead of burning the wait.
    $g = SshRemote 'sysctl -n machdep.piano_boot_guard' 1 8
    if ($g.ok -and $g.text -match 'pings') {
      StopCapture $capture
      "door: closed on this boot - $(($g.text -replace '\s+',' ').Trim()); the guard is petting its own watchdog, so only a set booted with piano-boot-guard-ping=0 can open this door"
      exit 1
    }
  }

  $deadline=(Get-Date).AddSeconds($(if($Mode -eq 'door'){$DoorWait}else{90})); $seen=$false; $asked=(Get-Date)
  while((Get-Date) -lt $deadline){ $d = & $fastboot devices 2>&1 | Out-String; if($d -match $Serial){ $seen=$true; break }; Start-Sleep -Seconds 3 }
  if(-not $seen){ "fastboot device not seen within $DoorWait s; leaving the tablet as it is"; exit 1 }
  "ABL reached $([int]((Get-Date) - $asked).TotalSeconds) s after the marker"
  & $fastboot -s $Serial reboot 2>&1 | Out-String | ForEach-Object { "fastboot reboot: $($_.Trim())" }
}
if($Mode -in @('shutdown','shell','detached')){ Start-Sleep -Seconds 70 }   # both ask launchd for the restart a minute
# out, so both are read after it has had its chance to stall
# Early slot refresh. A retry budget of zero makes ABL refuse boot_a within seconds of the reset, and the wait below would then sit
# out its whole HealthySeconds before the rescue at the bottom runs - thirteen minutes per leg for a two-second condition. Ask once,
# a minute after the reset: a tablet that answers in fastboot then was refused by ABL, so refresh the budget and reboot now. The
# rescue below stays as the backstop for the cases this probe cannot see (a console lost mid-boot, a boot that hangs before ABL
# would have refused anything).
if($Mode -notin @('abl','door')){
  Start-Sleep -Seconds 60
  $silence = $true
  if(Test-Path $log){ $silence = @((Get-Content $log -Tail 400 -ErrorAction SilentlyContinue) | Where-Object { $_ -notmatch '^### ' }).Count -eq 0 }
  # Grade the restart itself before anything else, because two of its states mean this round cannot end in a boot. The
  # console carries the whole story (see restart-evidence.ps1), and a park written 75 s after the trigger would otherwise
  # be read as a healthy window that simply expired.
  $rtext = ''
  if(Test-Path $log){ $rtext = ((Get-Content $log -Tail 3000 -ErrorAction SilentlyContinue) -join "`n") }
  if(Test-Path $trigger){ $rtext += "`n" + ((Get-Content $trigger -Tail 300 -ErrorAction SilentlyContinue) -join "`n") }
  $rv = Grade-Restart $rtext
  "restart: $($rv.State) - $($rv.Why)" + $(if($rv.TeardownMs){ "; userspace teardown took $($rv.TeardownMs) ms" } else { "" })
  if($rv.State -eq 'NOT-STARTED' -or $rv.State -eq 'BLIND'){
    # The console can miss a teardown whole: the shutdown notice comes back over the ssh channel and this capture only finds an
    # owner again once the board is up, so m1211c1 (2026-12-11 13:06) graded a real cold boot NOT-STARTED. The board's own
    # clock settles it: a boot epoch newer than the one read before the request can only be the boot this round asked for.
    $be = SshRemote 'sysctl -n kern.boottime' 2 12
    if($be.ok -and $be.text -match 'sec = ([0-9]+)'){
      $beEpoch = [int64]$Matches[1]
      if($beEpoch -gt $preEpoch){ $rv.State = 'CLOCK-PROVEN'; $rv.Why = "this boot began at $beEpoch, after the $preEpoch epoch read before the request, so the restart happened whatever the console caught"; "restart: CLOCK-PROVEN - $($rv.Why)" }
      else { "restart: the board answers with boot epoch $beEpoch, no newer than the pre-request $preEpoch, so the console verdict stands" }
    } else { 'restart: the board does not answer, so the console verdict stands' }
  }
  # A PARK ends the round, so it gets one confirmation first: the opt-0 line alone has already condemned a board that did
  # restart. ul175acc-cold1 (2026-12-08 10:50:45) read "opt 0" with no handler line, exited 3, and the board was back in
  # macOS eleven seconds later with its marker intact. Re-read after a window a reset cannot fit in: a parked board stays
  # silent, a restarting one has printed its ABL or boot lines by then.
  if($rv.State -eq 'PARK' -and (Test-Path $log)){
    # Bytes in the capture file, not a line count out of the tail window: that window holds 3000 lines, the boot after a
    # reset replays the retained log into it, and a saturated window reads as frozen - which is how m1211c2 (2026-12-11 13:12)
    # was confirmed parked while its next boot banner had already been written 20 s earlier.
    $parkLines = [int64](Get-Item $log -ErrorAction SilentlyContinue).Length
    Start-Sleep -Seconds 90
    $rtext2 = ((Get-Content $log -Tail 3000 -ErrorAction SilentlyContinue) -join "`n")
    if(Test-Path $trigger){ $rtext2 += "`n" + ((Get-Content $trigger -Tail 300 -ErrorAction SilentlyContinue) -join "`n") }
    $rv2 = Grade-Restart $rtext2
    $parkLines2 = [int64](Get-Item $log -ErrorAction SilentlyContinue).Length
    if($rv2.State -ne 'PARK'){ "park: not confirmed - the console now reads $($rv2.State) ($($rv2.Why)), so the round keeps its own wait"; $rv = $rv2 }
    elseif($parkLines2 -gt $parkLines){ "park: not confirmed - $($parkLines2 - $parkLines) console bytes arrived after the opt-0 line, so the board is not sitting silent" }
    else{ "park: confirmed - 90 s after the opt-0 line the console has gained nothing and still reads PARK" }
  }
  if($rv.State -eq 'PARK'){
    # "only a power cycle ends it" describes a set with nothing behind the park. This one carries its own failover
    # (the boot's line says it: piano-restart-failover armed for the reboot_kernel restart, "the tablet resets on its own
    # if it is still here at 902 s"), and ul182's two opts-0 parks on 2026-12-08 did end by themselves 142 s and about
    # 150 s after the ask, each coming back healthy with its marker. So the unattended move is to wait for that reset and
    # grade the boot it delivered - the restart's own provenance stays in this log (restart:, park:, restart budget:) and
    # the table reads the budget line as its own row.
    $from = (Get-Date)
    $seen0 = [Math]::Max($parkLines, $(if ($parkLines2) { $parkLines2 } else { 0 }))
    "park: waiting up to $ParkWait s for the board's own failover to end it, with nothing asked of the owner"
    $back = $false; $seen = $seen0
    while ((Get-Date) -lt $from.AddSeconds($ParkWait)) {
      Start-Sleep -Seconds 20
      if (Test-Path $log) {
        $seen = [int64](Get-Item $log -ErrorAction SilentlyContinue).Length
        if ($seen -gt $seen0) { $back = $true; break }
      }
      # The console can stay silent through a park's own boot when the port had another owner, and then this wait condemns a
      # board that came back by itself: m1211c2 (2026-12-11 13:12) was reset by its failover and answered ssh at 13:17 while
      # this loop saw nothing. The board's clock is the second witness, and it is the same witness the restart verdict uses.
      if (-not $back) {
        $pb = SshRemote 'sysctl -n kern.boottime' 1 8
        if ($pb.ok -and ($pb.text -match 'sec = ([0-9]+)') -and ([int64]$Matches[1] -gt $preEpoch)) {
          $back = $true; "park: the board's own clock says it restarted at $($Matches[1]), after the $preEpoch epoch read before the request, though the console caught nothing"; break
        }
      }
    }
    if (-not $back) {
      "### round $Name PARK - $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss'); the board is alive without userspace and its failover has not ended it in $ParkWait s"
      exit 3
    }
    "park: the board ended it by itself - $($seen - $seen0) console bytes $([int]((Get-Date) - $from).TotalSeconds) s after the opt-0 line, and no button was asked for; grading the boot that follows"
  }
  $inbox0 = (((& $fastboot devices 2>&1) | Out-String) -match $Serial)
  if($inbox0 -and $silence){
    Refresh-Slot 'a minute after the reset the tablet answers in fastboot and the console has said nothing' | ForEach-Object { "early: $_" }
    ((& $fastboot -s $Serial reboot 2>&1) | Out-String) -split "`r?`n" | Where-Object { $_.Trim() } | ForEach-Object { "early: fastboot reboot $($_.Trim())" }
  }
}
$healthy=''; $store=''; $launchd=''; $armed=''; $inferred=''; $clSeen = 0; $clAt = $null; $budget=''
$deadline=(Get-Date).AddSeconds($HealthySeconds)
while((Get-Date) -lt $deadline){
  if(Test-Path $log){
    $t = Get-Content $log -Raw -ErrorAction SilentlyContinue
    if($t){ if(-not $armed   -and $t -match '(?m)^.*piano-boot-guard: armed:.*$'){ $armed=$Matches[0] }
            if(-not $store   -and $t -match '(?m)^.*NativeRamBlock: Data store state.*$'){ $store=$Matches[0] }
            if(-not $launchd -and $t -match '(?m)^.*piano-boot-guard: exec of launchd.*$'){ $launchd=$Matches[0] }
            if(-not $healthy -and $t -match '(?m)^.*piano-boot-guard: healthy after.*$'){ $healthy=$Matches[0]; break }
            if(-not $budget  -and $t -match '(?m)^.*piano-restart-failover: (armed for the|a restart that is still here).*$'){ $budget=$Matches[0] } }
  }
  # The gadget's CDC-ACM function re-enumerates mid-boot, and a capture that loses the handle mid-reset then never sees the
  # healthy line even though the boot completed (ul34x-cold2). Two minutes without a byte says "console lost", and the board
  # itself answers over ssh: a kern.boottime after the trigger is a boot that got somewhere.
  # Age the console, not the file. capture-com writes its own beat every ~20 s ("### alive: N port(s) open, 0 byte(s) since the
  # last beat", "### open failed COM5 : ..."), so the file's mtime reads "console alive" even when the gadget is gone or another
  # process holds the ports: ul58-cold1 at 20:12 had a second capture sitting on COM5, this round's capture never opened a port,
  # and the round ran the whole HealthySeconds without once reaching the ssh inference described above. Console lines carry no
  # timestamps, so age the console by the console lines it wrote.
  $cl = 0
  if(Test-Path $log){ $cl = @((Get-Content $log -Tail 400 -ErrorAction SilentlyContinue) | Where-Object { $_ -notmatch '^### ' }).Count }
  if($cl -gt $clSeen){ $clSeen = $cl; $clAt = Get-Date }
  $age = if($clAt){ [math]::Round(((Get-Date) - $clAt).TotalSeconds, 1) } else { 999.0 }
  if($age -gt 120){
    $p = SshRemote "sysctl -n kern.boottime; sysctl -n machdep.piano_boot_guard; date +%s" 1 8
    if($p.ok){
      $bs = [regex]::Match($p.text,'sec = (\d+)').Groups[1].Value
      if($bs -and [int64]$bs -gt $preEpoch){ $gline=[regex]::Match($p.text,'(?m)^.*healthy after.*$').Value; $inferred = if($gline){ "console silent $([int]$age)s, machdep.piano_boot_guard read over ssh says: $gline" } else { "console silent $([int]$age)s, kern.boottime $bs is after the trigger $preEpoch and ssh answers" }; break }
    }
  }
  Start-Sleep -Seconds 10
}
StopCapture $capture
if (-not $healthy) {
  $inbox = (((& $fastboot devices 2>&1) | Out-String) -match $Serial)
  if ($inbox) {
    Refresh-Slot "no healthy line arrived and the tablet is answering in fastboot"
    ((& $fastboot -s $Serial reboot 2>&1) | Out-String) -split "`r?`n" | Where-Object { $_.Trim() } | ForEach-Object { "fastboot reboot after the slot refresh: $($_.Trim())" }
    Start-Sleep -Seconds 200
    # A boot that needed the guard's reset into ABL and this rescue still has to be judged: the capture window is over, so the
    # evidence here is the board itself. Say which path it took instead of calling it a missing healthy line.
    if (-not $inferred) {
      $p2 = SshRemote "sysctl -n machdep.piano_boot_guard; sysctl -n kern.boottime" 3 10
      if ($p2.ok) {
        $bs2 = [regex]::Match($p2.text,'sec = (\d+)').Groups[1].Value
        if ($bs2 -and [int64]$bs2 -gt $preEpoch) { $g2=[regex]::Match($p2.text,'(?m)^.*healthy after.*$').Value; $inferred = if($g2){ "the boot needed the guard reset and the ABL rescue; machdep.piano_boot_guard over ssh says: $g2" } else { "the boot needed the guard reset and the ABL rescue; kern.boottime $bs2 is after the trigger $preEpoch and ssh answers" } }
      }
    }
  }
}
# 0079 reads its budget from the boot arguments, and its own arm line prints in the dying moments of the old kernel, where the
# USB console is already gone: three cold boots on ul141 captured PianoDwc3 traffic and no failover line at all. The value the
# kernel holds for this boot is still readable over ssh, so name that source instead of reporting a missing arm line as if the
# restart had gone out without a watchdog budget.
$budgetNote = "MISSING - this restart never printed its own arm line: arm() declined or was already armed earlier in this boot"
if ($budget) {
  $budgetNote = ($budget -replace "^.*piano-restart-failover", "piano-restart-failover").Substring(0, [Math]::Min(150, $budget.Length))
} else {
  $ba = SshRemote "sysctl -n kern.bootargs" 2 10
  if ($ba.ok -and $ba.text -match "piano-restart-failover=[0-9]+") {
    $budgetNote = ($Matches[0] + " read from kern.bootargs on this boot (0079 takes its budget from the boot arguments; the arm line prints as the old kernel dies, where the USB console is already gone)")
  }
}
"armed:   $armed"
"store:   $(if($store){ ($store -replace '^.*Data store state','Data store state').Substring(0,[Math]::Min(150,$store.Length)) }else{'MISSING'})"
"launchd: $launchd"
"restart budget: $budgetNote"
"healthy: $(if($healthy){$healthy}else{'MISSING'})"
$r = SshRemote "date '+%F %T'; sysctl kern.boottime; sysctl -n machdep.piano_boot_guard; uptime; cd /Users/piano/Piano-marks; md5 $Marker.txt; ls | wc -l" 12
if(-not $r.ok){ "READBACK FAILED after retries: $($r.text.Trim())"; "### round $Name FAIL no ssh read-back $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')"; exit 1 }
"READBACK at $(Get-Date -Format HH:mm:ss)`n$($r.text)"
# The join is part of a cold boot now: airportd stays off the interface (tooling/native/piano-wifi-airportd.ps1), the
# ladder runs once at level 7, and a desktop without a network is not daily-usable. Give the supplicant its window.
# The address moves across the reboot, so this reads whatever the round is now talking to.
Start-Sleep -Seconds 20
$wf = SshRemote "ifconfig en0 | grep -E 'inet |status'; route -n get default 2>&1 | grep -m1 gateway; curl -s -o /dev/null -w 'https=%{http_code}' --max-time 12 https://www.apple.com/library/test/success.html; launchctl print-disabled system 2>/dev/null | grep airportd | head -1" 4 25
"wifi:    $(if($wf.ok){($wf.text -replace '\s+',' ').Trim()}else{'MISSING - ' + $wf.text.Trim()})"
# The panel can be dark with a healthy kernel. A logout writes lastUser=loggedOut into loginwindow plist and the
#next boot stops short of a desktop: the cold-boot triple on 2026-12-08 passed three boots in exactly that state,
#with WindowServer up, no console user, no Dock and the scanout still showing the boot framebuffer.
# A cold boot reaches ssh well before loginwindow puts a user on the console, and the desktop - not the kernel - is what the
# daily-use rows are graded on, so the session gets a window of its own instead of one shot five seconds after the network leg.
# who pads its columns, so a literal "piano console" never matches anything: all three legs of the cold triple on
# 2026-12-08 were condemned by that check while the board had a desktop (who read "piano" plus twelve spaces plus
# "console", Dock at pid 1225). Read the fields instead of the joined line, and let the desktop - Dock - say whether
# the session is really up.
$ss = $null
$consoleUser = ''
$dockPid = ''
for ($try = 0; $try -lt 10; $try++) {
  Start-Sleep -Seconds 15
  $ss = SshRemote "who; pgrep -x Dock | head -1; launchctl print gui/501 2>&1 | head -1" 4 20
  if (-not $ss.ok) { continue }
  $ssLines = @(($ss.text -split "`r?`n") | ForEach-Object { $_.Trim() } | Where-Object { $_ })
  $consoleUser = ($ssLines | Where-Object { $_ -match 'piano\s+console' } | Select-Object -First 1)
  $dockPid = ($ssLines | Where-Object { $_ -match '^\d+$' } | Select-Object -First 1)
  if ($consoleUser -and $dockPid) { break }
}
"session: $(if(-not $ss.ok){'MISSING - ' + $ss.text.Trim()}elseif($consoleUser){'console user piano, Dock ' + $(if($dockPid){'pid ' + $dockPid}else{'not running'})}else{'no console user; who read: ' + (($ss.text -replace '\s+',' ').Trim())})"
$rbBoot = [regex]::Match($r.text,'sec = (\d+)').Groups[1].Value
$reasons = @()
if(-not $want){ $reasons += 'the written marker md5 was never parsed' }
elseif($r.text -notmatch [regex]::Escape($want)){ $reasons += "the marker $Marker.txt does not read back as $want" }
if(-not $rbBoot -or [int64]$rbBoot -le $preEpoch){ $reasons += "kern.boottime $(if($rbBoot){$rbBoot}else{'unreadable'}) is not after the trigger $preEpoch" }
if(-not $healthy -and -not $inferred){ $reasons += 'no healthy line and no ssh inference' }
if(-not $ss.ok){ $reasons += "the session leg did not answer over ssh: " + $ss.text.Trim() }
elseif(-not $consoleUser){ $reasons += "no Aqua console session this boot (who reads no piano on console): loginwindow stopped short of the desktop, so the panel keeps the boot framebuffer - check lastUser in /Library/Preferences/com.apple.loginwindow.plist (loggedOut stops the auto-login that the desktop needs); who read " + (($ss.text -replace '\s+',' ').Trim()) }
elseif(-not $dockPid){ $reasons += 'a console user is on the panel but Dock is not running, so the desktop never finished coming up' }
if(-not $wf.ok){ $reasons += "the network leg did not answer over ssh: " + $wf.text.Trim() }
elseif($wf.text -notmatch 'status: active'){ $reasons += "en0 is not associated on this boot (the ladder is one-shot per boot, so grade it after a reboot with tooling/native/piano-wifi-airportd.ps1 -Mode check)" }
if($reasons){ $why = $reasons -join '; '; "### round $Name FAIL $why $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')"; Stop-Transcript | Out-Null; exit 1 }
"### round $Name PASS marker $want read back, boot $rbBoot after $preEpoch, healthy $(if($healthy){'console'}else{'inferred'}) $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')"
Stop-Transcript | Out-Null
exit 0

