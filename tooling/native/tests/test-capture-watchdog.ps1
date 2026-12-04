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

if ($script:fail) { Write-Output ('FAILURES: ' + $script:fail); exit 1 }
Write-Output 'capture watchdog: all checks passed'
