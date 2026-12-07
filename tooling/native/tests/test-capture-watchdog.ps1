# The resident console capture is what lets a round say which hop ate a frame, and it can wedge inside the serial driver with
# the port held: on 2026-12-05 its segment held zero bytes for thirteen minutes with a 30 s heartbeat configured. The
# supervisor is the outside guard that branch never had, so its states are graded here, and the shape that would make it
# useless - a supervisor that starts another supervisor - is pinned.
#   powershell -NoProfile -ExecutionPolicy Bypass -File tooling/native/tests/test-capture-watchdog.ps1
$ErrorActionPreference = 'Stop'
Set-Location (Join-Path $PSScriptRoot '..\..\..')
$src = Get-Content tooling\native\capture-com.ps1 -Raw
$script:fail = 0
function Check([string]$Name, [bool]$Ok, [string]$Detail) {
  if ($Ok) { Write-Output ('ok   ' + $Name) } else { $script:fail++; Write-Output ('FAIL ' + $Name + ' | ' + $Detail) }
}

# Load only the predicate, never the capture: the file's body opens serial ports the moment it runs.
$m = [regex]::Match($src, '(?s)function Test-ResidentStall.*?\r?\n\}\r?\n')
Check 'the stall predicate is a function a test can load' ($m.Success) 'no Test-ResidentStall to load'
if (-not $m.Success) { Write-Output ('FAILURES: ' + $script:fail); exit 1 }
Invoke-Expression $m.Value

$t0 = Get-Date '2026-12-05 01:00:00'
$old = $t0.AddDays(-1)
Check 'a fresh segment is ok' ((Test-ResidentStall $t0 $t0.AddSeconds(30) 240 $old) -eq 'ok') 'a healthy child looked stalled'
Check 'a silent child is stalled' ((Test-ResidentStall $t0 $t0.AddSeconds(241) 240 $old) -eq 'stalled') 'the wedge that happened at 01:11 would not be killed'
Check 'a child that never opened a segment is unborn' ((Test-ResidentStall ([Nullable[datetime]]$null) $t0.AddMinutes(5) 90 $t0) -eq 'unborn') 'a child holding the port while writing nothing would be kept'
Check 'a child still starting is not killed' ((Test-ResidentStall ([Nullable[datetime]]$null) $t0.AddSeconds(30) 90 $t0) -eq 'starting') 'a slow start would be killed'
Check 'a missing segment with no start time is not guessed' ((Test-ResidentStall ([Nullable[datetime]]$null) $t0.AddMinutes(5) 90 ([Nullable[datetime]]$null)) -eq 'starting') 'no start time cannot prove a stall'

# Supervision has to be exactly one level deep, and the child has to be the process that is graded. On 2026-12-05 07:12 the
# supervisor started children that entered the supervisor branch themselves: 103 processes in four minutes, each one opening
# the ports, and the resident segment never grew. The branch table below and the words on the child are what pin that out.
$childArgs = [regex]::Match($src, '\$psi\.Arguments = .*')
Check 'the child is named by the argument string the supervisor builds' ($childArgs.Success) 'no child argument string to grade'
Check 'the child is told it is the supervised one' ($childArgs.Value -match '-Supervised') ('without -Supervised the child re-enters the supervisor branch: ' + $childArgs.Value)
Check 'the child is resident, which is what keeps it rotating segments' ($childArgs.Value -match '-Resident') $childArgs.Value
Check 'the child inherits the heartbeat it is graded by' ($childArgs.Value -match 'HeartbeatSeconds') $childArgs.Value

$tb = [regex]::Match($src, "(?s)function Resolve-ResidentBranch.*?\r?\n\}\r?\n")
Check 'the branch table is a function a test can load' ($tb.Success) 'no Resolve-ResidentBranch to load'
if ($tb.Success) {
  Invoke-Expression $tb.Value
  Check 'a one-shot invocation captures once' ((Resolve-ResidentBranch $false $false) -eq 'once') 'a plain capture was routed somewhere else'
  Check 'a bare -Resident supervises' ((Resolve-ResidentBranch $true $false) -eq 'supervisor') 'nobody would watch the wedge'
  Check 'the supervised child captures' ((Resolve-ResidentBranch $true $true) -eq 'capture') 'the supervised child would supervise and spawn another level'
  Check 'the supervisor runs the table' ($src -match 'if \(\$branch -eq .supervisor.\)') 'the branch was chosen by hand again'
  Check 'the table is called with plain values' ($src -match 'Resolve-ResidentBranch \$Resident \$Supervised') 'a cast in argument position fails the binding and drops the supervisor to a one-shot capture'
}
Check 'the supervisor holds a real handle on its child' ($src -match '\[Diagnostics\.Process\]::Start\(\$psi\)') 'Start-Process -PassThru with -WindowStyle returns nothing, which is what made the storm'
Check 'a storm of children stops rather than continues' ($src -match '\$quick -ge 10') 'nothing counts children that die at once'
Check 'the supervisor names its child segment by creation, not by last write' ($src -match 'CreationTime -ge ') 'a silent child would be invisible to the watchdog'

# Who owns the console port is decided from the marker alone, so the whole decision table lives here. The shape that cost
# the park of 2026-12-06 07:07: a foreground round whose ports were already dead kept its marker for the whole window, and
# the resident stood down for 17 heartbeats ("no port opened") while the board died without a single byte captured.
$py = [regex]::Match($src, "(?s)function Resolve-PauseYield.*?\r?\n\}\r?\n")
Check "the yield decision is a function a test can load" ($py.Success) "no Resolve-PauseYield to load"
if ($py.Success) {
  Invoke-Expression $py.Value
  function Y($present, $alive, $age, $adv, $open) {
    Resolve-PauseYield -MarkerPresent $present -OwnerAlive $alive -AgeSeconds $age -AdvertisesPorts $adv -OpenPorts $open -GraceSeconds 25 -StaleSeconds 600
  }
  Check "no marker means the resident owns the ports" ((Y $false $true 0 $true 0) -eq "capture") "a resident that waits for nothing would miss the reboot it exists to catch"
  Check "a marker whose owner died is not a round" ((Y $true $false 5 $true 1) -eq "capture") "a killed shell would silence the resident again (2026-12-01 09:54)"
  Check "a round that has not had its turn yet gets the port" ((Y $true $true 8 $true 0) -eq "yield") "taking the port back before the grace would hand the round Access denied (2026-12-05 17:38)"
  Check "a round holding two ports keeps the resident off them" ((Y $true $true 300 $true 2) -eq "yield") "the resident would steal the console from a boot it is supposed to leave alone"
  Check "a sender that does not advertise is left alone" ((Y $true $true 120 $false 0) -eq "yield") "piano-shell and abl-menu-probe hold the port on purpose for longer than the grace"
  Check "a round with no port after the grace is not believed" ((Y $true $true 30 $true 0) -eq "capture") "this is exactly the 07:07 park: the round stood on a dead gadget and nothing was captured"
  Check "a stale marker is a crashed capture, not a round" ((Y $true $true 601 $true 3) -eq "capture") "the ten-minute rule still applies to a round that really holds ports"
  Check "a capture never yields to the marker it wrote itself" ((Resolve-PauseYield -MarkerPresent $true -OwnerAlive $true -AgeSeconds 300 -AdvertisesPorts $true -OpenPorts 3 -GraceSeconds 25 -StaleSeconds 600 -OwnerPid 4242 -SelfPid 4242) -eq "capture") "ul169bacc cold1, cold2 and cold3 each spent their boot standing down to their own marker, so no console line survived a reboot"
  Check "another owner still keeps the resident off the ports" ((Resolve-PauseYield -MarkerPresent $true -OwnerAlive $true -AgeSeconds 300 -AdvertisesPorts $true -OpenPorts 3 -GraceSeconds 25 -StaleSeconds 600 -OwnerPid 4242 -SelfPid 99) -eq "yield") "the rule that protects a round holding COM5 must still hold"
  Check "the caller names itself and the marker owner" ($src.Contains('-SelfPid $PID') -and $src.Contains('-OwnerPid $ownerPid')) "the predicate cannot decide a self-yield it is never told about"
  Check "the grace is the caller-s parameter" ($src -match "-GraceSeconds \`$YieldGraceSeconds") "a tuned grace would not reach the predicate"
  Check "the round advertises its port count in the marker" ($src -match "ports=\`$advertised") "the predicate would never see the zero"
  Check "the marker starts at zero ports" ($src -match "\`$OutFile ports=0") "a marker without a count before the first poll is indistinguishable from a senders"
}


# The mailbox is why a restart leg no longer has to hold COM5 to type a verb. The shape it replaces: slot-rearm asked for
# the marker, opened nothing, the resident stood down, and the panic the restart took at 13:23:28 printed into that window.
$pm = [regex]::Match($src, '(?s)function Resolve-SendLine.*?\r?\n\}\r?\n')
Check 'the mailbox parser is a function a test can load' ($pm.Success) 'no Resolve-SendLine to load'
if ($pm.Success) {
  Invoke-Expression $pm.Value
  $cr = [char]13
  $good = Resolve-SendLine -Text ('port=COM5' + $cr + 'reset fastboot') -MonitorPort 'COM5'
  Check 'a box for this port with a verb is taken' ($good -and $good.Line -eq 'reset fastboot' -and $good.Port -eq 'COM5') 'the verb a sender left was not read back'
  Check 'a box for another port stays where it is' ($null -eq (Resolve-SendLine -Text ('port=COM6' + $cr + 'live on') -MonitorPort 'COM5')) 'a COM5 capture would eat a line meant for COM6'
  Check 'a box with no port line is not a request' ($null -eq (Resolve-SendLine -Text 'reset fastboot' -MonitorPort 'COM5')) 'a half-written box must not be typed'
  Check 'a box with no verb is not a request' ($null -eq (Resolve-SendLine -Text ('port=COM5' + $cr + '   ') -MonitorPort 'COM5')) 'an empty verb would send a bare newline'
  Check 'the capture types the verb through the port it names' ($src -match 'ports\[\$asked\.Port\]\.Write\(\$asked\.Line') 'a verb typed into the wrong port is not the verb'
  Check 'the capture writes the reply the sender waits for' ($src -match 'Set-Content -Path \$sentbox') 'a sender would wait for a proof that never arrives'
  Check 'the two ends share a directory' ($src -match '\.send' -and $src -match '\.sent') 'the sender and the capture would be looking in different places'
  $pc = Get-Content tooling/native/piano-console.ps1 -Raw
  Check 'piano-console has the send-through-capture switch' ($pc -match '\[switch\]\$NoReply') 'a verb sender would still take the ports'
  Check 'piano-console falls back when no capture answers' ($pc -match 'no resident capture answered') '-NoReply with no resident capture would hang the leg'
  Check 'piano-console believes only a reply naming its port' ($pc -match 'Escape\(\$Port\)') 'a reply for another port would be believed'
  Check 'the restart leg asks through the mailbox' ((Get-Content tooling/native/slot-rearm.ps1 -Raw) -match '-NoReply') 'the leg that lost the 13:23 panic still grabs the ports'
  Check 'the park exit asks through the mailbox' ((Get-Content tooling/native/park-exit.ps1 -Raw) -match '-NoReply') 'a rescue send would silence the capture again'
}
if ($script:fail) { Write-Output ('FAILURES: ' + $script:fail); exit 1 }
Write-Output 'capture watchdog: all checks passed'
