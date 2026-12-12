# The unattended door (docs/boot-guard.md): a boot set built with piano-reset-after=<N> and piano-reset-to=bootloader comes
# back to ABL fastboot by itself, so the board no longer needs a hand on the power key. This is the other half of that pair:
# it sits on the wire and decides what happens on every arrival. With a pending image it writes that boot set; without one it
# simply reboots the installed system, which keeps the tablet cycling through macOS instead of parked at ABL. And after a write
# it asks whether the tablet came back at all, because a set that does not boot would otherwise end the unattended window: the
# serial log advancing means it is up, arriving at fastboot before it ever printed means the write did not boot, and the
# rollback image is then written back without waiting for a person.
#   tooling/native/door-loop.ps1                      # reboot whatever comes back, until the budget ends
#   echo ul126-fix.img > logs\door-pending.txt        # queue a boot set (a leaf under out\persistent), one line per arrival
#   tooling/native/door-loop.ps1 -SelfTest            # grade the decisions with no wire, no board and no write
param([int]$Minutes = 720, [string]$Pending = 'logs\door-pending.txt', [string]$Unit = '7ccdd855',
      [string]$Tag = 'doorloop', [int]$PollSeconds = 20, [int]$MinGapSeconds = 90,
      [string]$Rollback = '', [int]$ComebackMinutes = 12,
      [string]$Ledger = 'out\persistent\installed.json',
      [string]$SerialDir = 'logs\usb-console\resident', [switch]$SelfTest, [switch]$NoChain)
$ErrorActionPreference = 'Continue'
Set-Location (Join-Path $PSScriptRoot '..\..')
$PS = 'C:\WINDOWS\System32\WindowsPowerShell\v1.0\powershell.exe'
$F = 'out\pt33\platform-tools\fastboot.exe'
$log = 'logs\' + $Tag + '.log'
function L([string]$m) { $line = (Get-Date -Format 'MM-dd HH:mm:ss') + ' | ' + $m; Add-Content -Path $log -Value $line; $line }

function Test-OnWire([string]$out, [string]$unit) {
  foreach ($line in ($out -split "`r?`n")) {
    if ($line -match ('(^\s*' + [regex]::Escape($unit) + '\b.*\bfastboot\b)')) { return $true }
  }
  return $false
}

# The whole arrival decision, as a pure function, so it can be graded without a wire. A half-written pending file, an image that is
# not there, or a queue that has already been drained must all end in a reboot rather than a wrong write.
function Select-DoorAction([string]$wire, [string]$unit, [bool]$onWire, [string]$pendingText, [bool]$imageExists,
                           [string]$actualSha, [bool]$dueNow) {
  if (-not $onWire) { return @{ action = 'idle'; why = 'the unit is not in fastboot' } }
  if (-not $dueNow) { return @{ action = 'idle'; why = 'an arrival was served less than the gap ago' } }
  $leaf = ($pendingText -split '\s+')[0].Trim()
  if (-not $leaf) { return @{ action = 'reboot'; why = 'nothing queued: the installed system boots again' } }
  if (-not $imageExists) { return @{ action = 'hold'; why = 'queued ' + $leaf + ' is not under out\persistent' } }
  $want = (($pendingText -split '\s+') | Where-Object { $_ -match '^[0-9a-f]{64}$' } | Select-Object -First 1)
  if ($want -and $actualSha -and ($want.ToLower() -ne $actualSha.ToLower())) {
    return @{ action = 'hold'; why = 'queued ' + $leaf + ' is ' + $actualSha + ', the queue asked for ' + $want }
  }
  # The queue line's own 64-hex pin is the promise, and the writer re-hashes the file before it touches the ESP, so a missing
  # local hash does not stop the round - but with nothing to name, starting the writer would only make it die on -Expect.
  $pin = $(if ($actualSha) { $actualSha } elseif ($want) { $want } else { '' })
  if (-not $pin) { return @{ action = 'hold'; why = 'queued ' + $leaf + ' has no hash to write it under: neither the queue line nor Get-FileHash gave one' } }
  $why = 'queued ' + $leaf
  if ($want -and -not $actualSha) { $why += ' under the queue pin, the writer will re-hash it' }
  return @{ action = 'flash'; why = $why; sha = $pin }
}

# Did the write boot? Growing serial output is the only signal that does not need the tablet's cooperation, so it decides:
# bytes after the write mean macOS is up, fastboot before any such bytes means the new set never reached the console.
function Select-Comeback([long]$grew, [bool]$onWire, [double]$waitedMin, [int]$limitMin) {
  if ($grew -ge 5000) { return @{ state = 'alive'; why = 'the console is streaming again (' + $grew + ' bytes)' } }
  if ($onWire) { return @{ state = 'abl'; why = 'back in fastboot with no console output: the written set did not boot' } }
  if ($waitedMin -ge $limitMin) { return @{ state = 'silent'; why = 'no console and no fastboot after ' + [int]$waitedMin + ' min' } }
  return @{ state = 'wait'; why = 'still waiting for the first console output' }
}

# Which passes own the board while they run. A door that only knows one of them steals the arrival another pass is sitting in:
# the round's own `reset fastboot` walks into the door as an unqueued arrival, and the door either reboots it out from under the
# round or writes the queue over the ESP the round is writing. 2026-12-12: the list held only chain-after-write.ps1, so a round
# started by hand was not visible to a resident door at all. Graded by -SelfTest, because this predicate is the difference between
# a door that waits and a door that corrupts a round.
function Get-DoorHolders {
  return @('chain-after-write\.ps1', 'esp-write-round\.ps1', 'wait-abl-and-write\.ps1', 'flash-on-arrival\.ps1',
           'burn-retries-to-abl\.ps1', 'slot-rearm\.ps1', 'lease-ab\.ps1', 'chain-damage-ab\.ps1', 'switch-round\.ps1',
           'device-switch-round\.ps1', 'cold-boot-round\.ps1', 'hard-reset-round\.ps1', 'normal-restart-round\.ps1',
           'restart-timeline-round\.ps1', 'acceptance-rounds\.ps1', 'daily-checks\.ps1', 'overnight-suite\.ps1')
}

# The runs are whatever Get-CimInstance said, as objects with ProcessId and CommandLine; self is this loop's own pid.
function Select-DoorHold {
  param([object[]]$runs, [int]$self)
  foreach ($r in @($runs)) {
    if (-not $r) { continue }
    if ($r.ProcessId -eq $self) { continue }
    $cmd = [string]$r.CommandLine
    if (-not $cmd) { continue }
    foreach ($h in Get-DoorHolders) {
      if ($cmd -match $h) {
        $name = ([regex]::Match($cmd, '([A-Za-z0-9_-]+\.ps1)')).Groups[1].Value
        return @{ hold = $true; who = ('pid ' + $r.ProcessId + ' ' + $name) }
      }
    }
  }
  return @{ hold = $false; who = '' }
}

# What to write back when a written set does not boot. The installed system is the only image whose booting is proven by the fact
# that the tablet was running it, and out\persistent\installed.json names it, so the rollback is read from there: a pinned default
# rots (ul113-budget.img was two months of sets stale when a rollback went after it), and a previous install that is the very image
# about to be tried again would roll back to the same broken thing.
function Select-DoorRollback {
  param([string]$installed, [string]$aboutToWrite, [bool]$installedOnDisk, [string]$fallback, [bool]$fallbackOnDisk)
  if ($installed -and $installed -ne $aboutToWrite -and $installedOnDisk) {
    return @{ leaf = $installed; why = 'the set the tablet was running before this write' }
  }
  if ($installed -and -not $installedOnDisk) { return @{ leaf = ''; why = 'installed.json names ' + $installed + ', which is not under out\persistent' } }
  if ($fallback -and $fallbackOnDisk) { return @{ leaf = $fallback; why = 'the pinned -Rollback image' } }
  if ($fallback) { return @{ leaf = ''; why = '-Rollback ' + $fallback + ' is not under out\persistent' } }
  return @{ leaf = ''; why = 'nothing to fall back to: no previous install in the ledger and no -Rollback pin' }
}

if ($SelfTest) {
  $sha = ('a' * 64)
  $cases = @(
    @{ wire = ($Unit + ' fastboot'); on = $true; pend = ''; exists = $false; actual = ''; due = $true; want = 'reboot' },
    @{ wire = ''; on = $false; pend = 'ul126-fix.img'; exists = $true; actual = $sha; due = $true; want = 'idle' },
    @{ wire = ($Unit + ' fastboot'); on = $true; pend = 'ul126-fix.img'; exists = $true; actual = $sha; due = $true; want = 'flash' },
    @{ wire = ($Unit + ' fastboot'); on = $true; pend = ('ul126-fix.img ' + $sha); exists = $true; actual = ('b' * 64); due = $true; want = 'hold' },
    @{ wire = ($Unit + ' fastboot'); on = $true; pend = 'ul999-gone.img'; exists = $false; actual = ''; due = $true; want = 'hold' },
    @{ wire = ($Unit + ' fastboot'); on = $true; pend = 'ul126-fix.img'; exists = $true; actual = $sha; due = $false; want = 'idle' },
    @{ wire = ($Unit + ' fastboot'); on = $true; pend = ('ul126-fix.img ' + $sha); exists = $true; actual = ''; due = $true; want = 'flash' },
    @{ wire = ($Unit + ' fastboot'); on = $true; pend = 'ul126-fix.img'; exists = $true; actual = ''; due = $true; want = 'hold' },
    @{ wire = 'e4a3f1c0 fastboot'; on = $false; pend = ''; exists = $false; actual = ''; due = $true; want = 'idle' }
  )
  $bad = 0
  foreach ($c in $cases) {
    $r = Select-DoorAction -wire $c.wire -unit $Unit -onWire $c.on -pendingText $c.pend -imageExists $c.exists -actualSha $c.actual -dueNow $c.due
    if ($r.action -ne $c.want) { $bad++; Write-Output ('door: FAIL wanted ' + $c.want + ', got ' + $r.action + ' (' + $r.why + ')') }
  }
  $cb = @(
    @{ grew = 90000; on = $false; waited = 2; want = 'alive' },
    @{ grew = 120; on = $true; waited = 1; want = 'abl' },
    @{ grew = 0; on = $false; waited = 13; want = 'silent' },
    @{ grew = 0; on = $false; waited = 3; want = 'wait' }
  )
  foreach ($c in $cb) {
    $r = Select-Comeback -grew $c.grew -onWire $c.on -waitedMin $c.waited -limitMin 12
    if ($r.state -ne $c.want) { $bad++; Write-Output ('comeback: FAIL wanted ' + $c.want + ', got ' + $r.state) }
  }
  $mine = 9990
  $hold = @(
    @{ runs = @(); self = $mine; want = 'free' },
    @{ runs = @([pscustomobject]@{ ProcessId = 11; CommandLine = 'powershell -File tooling\native\chain-after-write.ps1 -Tag x' }); self = $mine; want = 'held' },
    @{ runs = @([pscustomobject]@{ ProcessId = 12; CommandLine = 'powershell -File tooling\native\esp-write-round.ps1 -ESP y.img' }); self = $mine; want = 'held' },
    @{ runs = @([pscustomobject]@{ ProcessId = $mine; CommandLine = 'powershell -File tooling\native\esp-write-round.ps1 -ESP y.img' }); self = $mine; want = 'free' },
    @{ runs = @([pscustomobject]@{ ProcessId = 13; CommandLine = 'powershell -File tooling\native\board-pulse.ps1 -Seconds 45' }); self = $mine; want = 'free' },
    @{ runs = @([pscustomobject]@{ ProcessId = 14; CommandLine = $null }); self = $mine; want = 'free' }
  )
  foreach ($c in $hold) {
    $r = Select-DoorHold -runs $c.runs -self $c.self
    $got = $(if ($r.hold) { 'held' } else { 'free' })
    if ($got -ne $c.want) { $bad++; Write-Output ('holder: FAIL wanted ' + $c.want + ', got ' + $got + ' (' + $r.who + ')') }
  }
  $rb = @(
    @{ inst = 'ul253-clean.img'; write = 'ul256-x.img'; on = $true;  fb = '';              fbon = $false; want = 'ul253-clean.img' },
    @{ inst = 'ul256-x.img';     write = 'ul256-x.img'; on = $true;  fb = 'ul9-pin.img';   fbon = $true;  want = 'ul9-pin.img' },
    @{ inst = 'ul200-gone.img';  write = 'ul256-x.img'; on = $false; fb = '';              fbon = $false; want = '' },
    @{ inst = '';                write = 'ul256-x.img'; on = $false; fb = 'ul9-pin.img';   fbon = $true;  want = 'ul9-pin.img' },
    @{ inst = '';                write = 'ul256-x.img'; on = $false; fb = '';              fbon = $false; want = '' }
  )
  foreach ($c in $rb) {
    $r = Select-DoorRollback -installed $c.inst -aboutToWrite $c.write -installedOnDisk $c.on -fallback $c.fb -fallbackOnDisk $c.fbon
    if ($r.leaf -ne $c.want) { $bad++; Write-Output ('rollback: FAIL wanted ' + ($c.want | Out-String).Trim() + ', got ' + ($r.leaf | Out-String).Trim() + ' (' + $r.why + ')') }
  }
  if ($bad) { Write-Output ('selftest: FAIL - ' + $bad + ' wrong verdict(s)'); exit 1 }
  Write-Output ('selftest: PASS - ' + ($cases.Count + $cb.Count + $hold.Count + $rb.Count) + ' decisions graded'); exit 0
}

function Read-Pending {
  if (-not (Test-Path $Pending)) { return @() }
  try { return @((Get-Content -Path $Pending | ForEach-Object { ($_ -replace "`r", '').Trim() }) | Where-Object { $_ }) } catch { L ('pending: unreadable: ' + $_.Exception.Message); return @() }
}
function SerialBytes {
  $f = Get-ChildItem $SerialDir -Filter '*.log' -ErrorAction SilentlyContinue | Sort-Object LastWriteTime -Descending | Select-Object -First 1
  if ($f) { return [long]$f.Length }
  return 0
}
function OnWire { return Test-OnWire -out ((& $F devices 2>&1 | Out-String)) -unit $Unit }
function Write-Set([string]$leaf, [string]$sha, [string]$roundTag) {
  if (-not $sha) { L ('  refuse to write ' + $leaf + ': no expected hash to hand the writer, so the arrival stays ABL'); return }
  L ('  writing ' + $leaf + ' (' + $sha + ') as ' + $roundTag)
  & $PS -NoProfile -ExecutionPolicy Bypass -File tooling\native\esp-write-round.ps1 -ESP $leaf -Expect $sha -Tag $roundTag -FromAbl 2>&1 |
    ForEach-Object { L ('  ' + $_) }
  L ('  esp-write-round exit=' + $LASTEXITCODE)
}

# The serial log only grows while macOS is up, so a rotation of the capture file is normal: compare against the newest file's
# own length at the time of the write and keep the largest seen since.
function Wait-Comeback([string]$what) {
  $start = Get-Date
  $base = SerialBytes
  for (;;) {
    Start-Sleep -Seconds 15
    $waited = ((Get-Date) - $start).TotalMinutes
    $grew = [math]::Max(0, (SerialBytes) - $base)
    $d = Select-Comeback -grew $grew -onWire (OnWire) -waitedMin $waited -limitMin $ComebackMinutes
    if ($d.state -eq 'wait') { continue }
    L ('comeback after ' + $what + ': ' + $d.state + ' - ' + $d.why)
    if ($d.state -eq 'alive') { $script:lastBooted = $what } else { $script:lastBooted = '' }
    return $d.state
  }
}

$end = (Get-Date).AddMinutes($Minutes)
$lastServe = (Get-Date).AddSeconds(-$MinGapSeconds - 5)
$served = 0
# The boot whose console is on the wire now: graded for the ADC feed (tooling/native/thermal-feed-round.ps1) at the next arrival,
# because a frozen skin feed is what pins the Adreno at its floor and every clock row on that boot belongs to the governor.
$lastBooted = ''
# The acceptance pass owns the board while it runs: a queue item flashed behind the suite's back would land in the middle of a
# switch round, and the `fastboot reboot` this loop sends to an arrival would stop the pass that is using that arrival.
$chain = $null
$chainBeats = 0
L ('door: watching ' + $Unit + ' in fastboot, budget ' + $Minutes + ' min, queue ' + $Pending + ', rollback from ' + $Ledger + $(if ($Rollback) { ' (pinned ' + $Rollback + ')' } else { '' }))
while ((Get-Date) -lt $end) {
  $wire = ''
  try { $wire = (& $F devices 2>&1 | Out-String) } catch { $wire = '' }
  $onWire = Test-OnWire -out $wire -unit $Unit
  $due = ((Get-Date) - $lastServe).TotalSeconds -ge $MinGapSeconds
  $pendingText = ''
  $exists = $false
  $sha = ''
  $leaf = ''
  if ($onWire -and $due) {
    # A queue with one line comes back as a bare string, and $string[0] is its first character: the 2026-12-05 18:45:47
    # arrival sat in HOLD on 'queued u is not under out\persistent' with ul126-trustlayer.img sitting right there.
    $queue = @(Read-Pending)
    $pendingText = if ($queue.Count) { $queue[0] } else { '' }
    $leaf = ($pendingText -split '\s+')[0].Trim()
    if ($leaf) {
      $path = Join-Path 'out\persistent' $leaf
      $exists = Test-Path $path
      if ($exists) { $sha = (Get-FileHash -Path $path -Algorithm SHA256).Hash.ToLower() }
    }
  }
  # A pass owns the board while it runs, whether this loop started it or somebody else did: the acceptance suite reboots the
  # tablet through its own legs, and a queue item flashed under it, or a `fastboot reboot` sent to the arrival it is sitting
  # in, both read as a broken set in that pass's own table.
  $runs = @(Get-CimInstance Win32_Process -Filter "Name='powershell.exe' OR Name='pwsh.exe'" -EA SilentlyContinue)
  $heldBy = Select-DoorHold -runs $runs -self $PID
  if ($chain -and -not $chain.HasExited) { $heldBy = @{ hold = $true; who = ('pid ' + $chain.Id + ' chain-after-write.ps1 (mine)') } }
  if ($heldBy.hold) {
    $chainBeats++
    if (($chainBeats % 30) -eq 1) { L ('door: standing by, ' + $heldBy.who + ' owns the board: the queue is not served') }
    Start-Sleep -Seconds $PollSeconds; continue
  }
  $d = Select-DoorAction -wire $wire -unit $Unit -onWire $onWire -pendingText $pendingText -imageExists $exists -actualSha $sha -dueNow $due
  if ($d.action -eq 'idle') { Start-Sleep -Seconds $PollSeconds; continue }
  $lastServe = Get-Date
  $served++
  if ($lastBooted) {
    $feed = 'logs\' + $lastBooted + '-thermalfeed.log'
    & $PS -NoProfile -ExecutionPolicy Bypass -File tooling\native\thermal-feed-round.ps1 -Tag $lastBooted -ConsoleDir $SerialDir 2>&1 | Out-Null
    L ('thermal feed for ' + $lastBooted + ': ' + (@(Get-Content $feed -ErrorAction SilentlyContinue | Select-Object -Last 1) -join ''))
    $lastBooted = ''
  }
  if ($d.action -eq 'hold') { L ('door: HOLD - ' + $d.why + ' (served ' + $served + ')'); Start-Sleep -Seconds $PollSeconds; continue }
  if ($d.action -eq 'reboot') {
    L ('door: arrival ' + $served + ': rebooting the installed system')
    (& $F reboot 2>&1 | Out-String).Trim() | ForEach-Object { L ('  fastboot reboot: ' + $_) }
    Start-Sleep -Seconds 10
    continue
  }
  L ('door: arrival ' + $served + ': ' + $d.why)
  $roundTag = $Tag + ('-' + $served)
  # Read the ledger before the write, not after: it is the only record of what the tablet was actually running, and it is what a
  # set that does not boot gets traded back for.
  $before = ''
  if (Test-Path $Ledger) {
    $before = ([regex]::Match((Get-Content $Ledger -Raw), '"image"\s*:\s*"([^"]+)"')).Groups[1].Value
    L ('  the installed set before this write: ' + $before)
  }
  Write-Set $leaf $d.sha $roundTag
  # A gate that refuses has written nothing, and the tablet is still sitting in ABL: the comeback below reads that as "the
  # written set did not boot" and asks for the rollback, which on 2026-12-05 18:47 went after ul113-budget.img for an image
  # the writer never touched. A refusal is a refusal - put the installed system back and leave the rebuild to the queue.
  $wlog = 'logs\' + $roundTag + '-flash.log'
  $refused = @(Get-Content $wlog -ErrorAction SilentlyContinue | Where-Object { $_ -match 'FAIL-0' })
  if ($refused.Count) {
    L ('door: the writer refused ' + $leaf + ' without writing: ' + $refused[-1].Trim())
    & $F -s $Unit reboot 2>&1 | Out-Null
    L 'door: the installed system is booting again; that queue line is spent, a rebuilt set has to be queued again'
    $rest0 = @($queue | Select-Object -Skip 1)
    Set-Content -Encoding ascii -Path $Pending -Value $(if ($rest0.Count) { $rest0 } else { '' })
    Start-Sleep -Seconds 10
    continue
  }
  $rest = @($queue | Select-Object -Skip 1)
  Add-Content -Path 'logs\door-served.txt' -Value ((Get-Date -Format 'MM-dd HH:mm:ss') + ' | ' + $leaf)
  Set-Content -Encoding ascii -Path $Pending -Value $(if ($rest.Count) { $rest } else { '' })
  L ('  queue: ' + $rest.Count + ' image(s) left')
  $state = Wait-Comeback $roundTag
  # The last write of the queue is where the night changes hands: the suite, the acceptance table and the sound legs hang off
  # chain-after-write, and it gets -WrittenByRound because this handoff happens after the write rather than before it. Only a
  # drained queue hands off, since a second arrival while the pass runs would install another set underneath the suite's legs;
  # -NoChain is there for a diagnostic round that only has to print something.
  if ($state -eq 'alive' -and -not $NoChain -and $rest.Count -eq 0) {
    $roundPrefix = $roundTag + 'acc'
    $chainLog = 'logs\' + $roundPrefix + '-chain.log'
    $chainArgs = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', 'tooling\native\chain-after-write.ps1',
                   '-Tag', $roundTag, '-Prefix', $roundPrefix, '-WrittenByRound')
    $chain = Start-Process $PS -ArgumentList $chainArgs -WindowStyle Hidden -WorkingDirectory (Get-Location).Path -PassThru
    L ('door: round ' + $roundTag + ' booted on a drained queue, handed the pass to chain-after-write (pid ' + $chain.Id + ', log ' + $chainLog + ')')
  }
  if ($state -eq 'abl') {
    $instOn = ($before -ne '') -and (Test-Path (Join-Path 'out\persistent' $before))
    $fbOn = ($Rollback -ne '') -and (Test-Path (Join-Path 'out\persistent' $Rollback))
    $pick = Select-DoorRollback -installed $before -aboutToWrite $leaf -installedOnDisk $instOn -fallback $Rollback -fallbackOnDisk $fbOn
    if (-not $pick.leaf) {
      L ('door: ' + $leaf + ' did not boot and there is nothing to write back: ' + $pick.why)
    } else {
      $rpath = Join-Path 'out\persistent' $pick.leaf
      $rsha = (Get-FileHash -Path $rpath -Algorithm SHA256).Hash.ToLower()
      L ('door: ' + $leaf + ' did not boot: writing ' + $pick.leaf + ' (' + $pick.why + ')')
      Write-Set $pick.leaf $rsha ($Tag + ('-' + $served + '-rollback'))
      $again = Wait-Comeback ($Tag + ('-' + $served + '-rollback'))
      L ('door: rollback came back: ' + $again)
    }
  }
  Start-Sleep -Seconds 10
}
L ('door: budget over after ' + $served + ' arrival(s)')
