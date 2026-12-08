# Build the acceptance record for one installed set out of the logs the legs already wrote, so the requirement table is
# produced from evidence rather than from memory. Read-only: it opens logs and writes one markdown file.
#   tooling/native/acceptance-summary.ps1 -Prefix ul39 [-Set ul39-120] [-Out logs\ul39-acceptance.md]
param([Parameter(Mandatory=$true)][string]$Prefix, [string]$Set = '', [string]$Out = '', [switch]$RequireGreen)
$ErrorActionPreference = 'Continue'
$D = Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
Set-Location $D
# A log the runner is still writing is not a broken record: read what you can and move on.
function Read-Safe([string]$path) { try { [IO.File]::ReadAllText($path) } catch { '' } }
. (Join-Path $PSScriptRoot 'video-path.ps1')   # the decoder row below grades the words the round wrote
. (Join-Path $PSScriptRoot 'flip-rate-ab.ps1')   # and this one grades the presentation path of the same round
$Prefixes = @($Prefix -split ',' | ForEach-Object { $_.Trim() } | Where-Object { $_ })
if (-not $Prefixes.Count) { $Prefixes = @($Prefix) }
# The legs are named per group (ul42colds, ul42hard, ul42sw2) while one record covers a whole installed set, so a record may
# span them: the shortest stem picks the files up and an alternation picks the verdict lines out of them.
$Stem = ($Prefixes | Sort-Object Length | Select-Object -First 1)
# One installed set accumulates log families: the pass that installed it names its legs after the set (ul141-*) while a
# later rerun names them after its own prefix (ul144-*). Reading only the shortest stem pinned the record to one family and
# every row the other family had already measured came up missing, so a stem is dropped only when a shorter prefix of the
# same record already globs it, and the surviving stems are all read.
# A dropped stem has to be one the shorter stem's file names actually reach. Logs are named <tag>-<leg>, so the stem ul145
# globs ul145-daily.log and nothing else: dropping ul145b because ul145 is a shorter string prefix hid every leg of the
# ul145b pass (2026-12-07 08:0x, fourteen rows came up missing with their logs on disk). Keep both.
$Stems = @($Prefixes | Where-Object { $me = $_; -not @($Prefixes | Where-Object { $_ -ne $me -and $_.Length -lt $me.Length -and $me.StartsWith($_ + '-') }).Count } | Select-Object -Unique)
if (-not ($Stems -contains $Stem)) { $Stems = @($Stem) + $Stems }
function Expand-Stems([string]$filter) {
  if ($Stems.Count -le 1 -or [string]::IsNullOrEmpty($filter) -or $filter.IndexOf($Stem) -lt 0) { return @($filter) }
  @($Stems | ForEach-Object { $filter.Replace($Stem, $_) })
}
function Unique-Files($items) { @($items | Group-Object FullName | ForEach-Object { $_.Group[0] }) }

$Alt = '(?:' + (($Prefixes | ForEach-Object { [regex]::Escape($_) }) -join '|') + ')'
$Any = @($Prefixes | ForEach-Object { 'logs\switch-rounds\*-' + $_ + '-*.md' })
if (-not $Set) { $Set = $Prefix }
if (-not $Out) { $Out = 'logs\' + $Prefixes[0] + '-acceptance.md' }
function Grab([string]$path, [string]$pattern) {
  if (-not (Test-Path $path)) { return @() }
  (Select-String -Path $path -Pattern $pattern | ForEach-Object { $_.Line.Trim() })
}
function GrabFiles($filter, [string]$pattern) {
  # Ascending on purpose: the callers read a verdict with Select-Object -Last 1, and Select-String walks the files in the
  # order handed to it, so a newest-first list made -Last 1 the OLDEST log and pinned every row to the first pass that
  # ever ran (2026-12-05: a leg that graded nothing because its shots outran the fixture window kept shadowing the rerun).
  $files = @(Unique-Files @(Get-ChildItem -Path (Expand-Stems $filter) -ErrorAction SilentlyContinue)) | Sort-Object LastWriteTime
  if (-not $files) { return @() }
  (Select-String -Path $files.FullName -Pattern $pattern | ForEach-Object { ($_.Filename + ': ' + $_.Line.Trim()) })
}
$row = [string[]]@()
# A round that ABL refused rescues itself inside cold-boot-round, and Refresh-Slot always prints
# "slot: refreshing because <why>" (cold-boot-round.ps1:35). A cold boot that needed that did not return by itself, so the
# row quotes the rescue rather than the PASS line the same round also printed. Every parked boot on 2026-12-04 had a
# stalled shutdown in front of it, and each --set-active=a put the retry budget back to 7.
function ParkLine($filter, [string]$round) {
  $open = '(?s)### round ' + $Alt + [regex]::Escape($round) + '.*?### round ' + $Alt + [regex]::Escape($round) + '(PASS|FAIL)'
  foreach ($f in @(Unique-Files @(Get-ChildItem -Path (Expand-Stems $filter) -ErrorAction SilentlyContinue))) {
    $txt = ''
    try { $txt = [IO.File]::ReadAllText($f.FullName) } catch { continue }   # the runner still holds its own redirect open
    $m = [regex]::Match($txt, $open)
    if (-not $m.Success) { continue }
    $p = [regex]::Match($m.Value, '(?m)^.*slot: refreshing because.*$')
    if ($p.Success) { return ($f.Name + ': ' + ($p.Value -replace '\s+', ' ').Trim()) }
  }
  return ''
}
# --- the acceptance verdict (host-tested: tooling/native/tests/test-acceptance-verdict.ps1) ---
# The table's own states are PASS, FAIL, missing, not run, evidence and see quotes. Counting an open row means counting the
# STATE column: the old `missing|FAIL` scan looked at the whole row, so a PASS row whose quoted evidence happened to contain
# the word (a leg that logged "no missing frames") was reported as open, and a row that only quotes evidence was neither
# open nor green. Green is a row whose state is PASS, none (nothing bad was found) or evidence (a measurement, not a gate).
function AcceptanceVerdict([string[]]$rows) {
  $open = @(); $info = 0; $green = 0
  foreach ($r in $rows) {
    $cells = @($r -split ' \| ')
    $state = if ($cells.Count -ge 2) { $cells[1].Trim() } else { '' }
    if ($state -in @('PASS', 'none')) { $green++ }
    elseif ($state -in @('evidence')) { $info++ }
    else { $open += , @(($cells[0] -replace '^\|\s*', '').Trim(), $state) }
  }
  $line = if ($open.Count -eq 0) { 'ACCEPTANCE: PASS (' + $green + ' green rows' + $(if ($info) { ', ' + $info + ' measurement rows' }) + ')' }
  else { 'ACCEPTANCE: OPEN (' + $open.Count + ' of ' + $rows.Count + ' rows not green: ' + (($open | Select-Object -First 8 | ForEach-Object { $_[0] + '=' + $_[1] }) -join '; ') + $(if ($open.Count -gt 8) { '; +' + ($open.Count - 8) + ' more' }) + ')' }
  @{ Open = $open.Count; Green = $green; Info = $info; Total = $rows.Count; Line = $line }
}
# --- end of the acceptance verdict ---

function Add($req, $state, $evidence) {
  $short = if ($evidence) { ($evidence | Select-Object -Last 3) -join ' ;; ' } else { '(none)' }
  if ($short.Length -gt 300) { $short = $short.Substring(0, 300) + '...' }
  $script:row += ('| ' + $req + ' | ' + $state + ' | ' + $short + ' |')
}
$L = @()
$L += '# ' + $Prefix + ' acceptance record'
$L += ''
$L += 'Set **' + $Set + '**, generated ' + (Get-Date -Format 'yyyy-MM-dd HH:mm') + ' by `tooling/native/acceptance-summary.ps1` from the leg logs. PASS below means the leg itself printed its verdict line; it is quoted, not paraphrased.'
$L += ''
$L += '| requirement | state | quoted evidence |'
$L += '|---|---|---|'

# A command channel that died mid-pass blinds legs without failing them: thirteen rows read missing on 2026-12-04 and the pass
# looked like thirteen hardware failures (docs/results-2026-12-04-the-acceptance-table-was-blind-and-the-four-hops-added-an-age-of-hours.md).
# resume-and-accept probes the channel before every step and keeps logs\<tag>-channel.log, so this reads the measurement rather
# than guessing; a pass from before that ledger falls back to the ssh words the leg logs happen to carry.
$chLed = @(Unique-Files @(Get-ChildItem -Path (Expand-Stems ('logs\' + $Stem + '*-channel.log')) -ErrorAction SilentlyContinue))
$chDown = @(); $chUp = 0
foreach ($f in $chLed) {
  foreach ($m in @(Select-String -Path $f.FullName -Pattern '^(\d\d-\d\d \d\d:\d\d:\d\d) \| ([^|]+) \| (UP|DOWN)')) {
    if ($m.Matches[0].Groups[3].Value -eq 'UP') { $chUp++ } else { $chDown += , @($m.Matches[0].Groups[1].Value, ($m.Matches[0].Groups[2].Value -replace '\s+',' ').Trim(), ($m.Line.Trim())) }
  }
}
if ($chLed.Count) {
  $chHits = @($chDown)
  $chTimes = @($chDown | ForEach-Object { $_[0] } | Sort-Object)
  $chSpan = if ($chTimes.Count) { ' between ' + $chTimes[0] + ' and ' + $chTimes[-1] } else { '' }
  if ($chDown.Count -eq 0) {
    Add 'command channel during the pass' 'none' (@($chUp.ToString() + ' probes answered before the ' + ($chUp + $chDown.Count) + ' steps of ' + $chLed[0].Name))
  } else {
    $steps = @($chDown | ForEach-Object { $_[1] } | Select-Object -Unique)
    Add 'command channel during the pass' 'FAIL' (@($chDown.Count.ToString() + ' of ' + ($chUp + $chDown.Count) + ' probes blind' + $chSpan + '; steps: ' + (($steps | Select-Object -First 6) -join ', ')) + @($chDown | Select-Object -First 2 | ForEach-Object { $_[2] }))
  }
} else {
  $chHits = @()
  foreach ($f in @(Unique-Files @(Get-ChildItem -Path (Expand-Stems ('logs\' + $Stem + '*.log')) -ErrorAction SilentlyContinue))) {
    foreach ($m in @(Select-String -Path $f.FullName -Pattern 'Connection refused|banner exchange|REFUSE: nothing answers|No route to host|Connection timed out')) {
      $mm = [regex]::Match($m.Line, '(\d{2}:\d{2}:\d{2})')
      $chHits += , @($f.Name, $(if ($mm.Success) { $mm.Groups[1].Value } else { '' }))
    }
  }
  $chTimes = @($chHits | ForEach-Object { $_[1] } | Where-Object { $_ } | Sort-Object)
  $chSpan = if ($chTimes.Count) { ' between ' + $chTimes[0] + ' and ' + $chTimes[-1] } else { '' }
  if ($chHits.Count -eq 0) {
    Add 'command channel during the pass' 'missing' @('no channel ledger and no ssh refusal in ' + @(Unique-Files @(Get-ChildItem -Path (Expand-Stems ('logs\' + $Stem + '*.log')) -ErrorAction SilentlyContinue)).Count + ' control logs: this pass predates the per-step probe')
  } else {
    Add 'command channel during the pass' 'FAIL' (("$($chHits.Count) ssh refusals$chSpan") + @($chHits | Select-Object -First 2 | ForEach-Object { $_[0] + ' ' + $_[1] }))
  }
}
# Installed-set identity: boot_a pin seen in the switch legs, Data store binding from the daily pass.
$idn = GrabFiles ('logs\switch-rounds\*' + $Stem + '*.md') 'image .+ sha256=[0-9a-f]{64}'
$store = GrabFiles ('logs\' + $Stem + '*-daily.log') 'lba=\d+ .*generation=\d+'
if ($idn) { Add 'installed set identity' 'evidence' $idn } else { Add 'installed set identity' 'missing' $null }
if ($store) { Add 'Data store binding' 'evidence' $store } else { Add 'Data store binding' 'missing' $null }

# Three cold boots, each with the provenance of the healthy verdict.
$colds = GrabFiles ('logs\*' + $Stem + '*.log') ('### round ' + $Alt + '-cold\d (PASS|FAIL)')
foreach ($n in 1..3) {
  $hit = $colds | Where-Object { $_ -match ('cold' + $n + ' ') }
  $park = ParkLine ('logs\*' + $Stem + '*.log') ('-cold' + $n + ' ')
  if ($hit -and $park) { Add ('cold boot ' + $n) 'FAIL' (@('ABL refused this boot and only a host opened the door: ' + $park) + @($hit)) }
  elseif ($hit) { Add ('cold boot ' + $n) $(if ($hit -match 'PASS') { 'PASS' } else { 'FAIL' }) $hit }
  else { Add ('cold boot ' + $n) 'missing' $null }
}

# Whether the restart this round asked for actually took its watchdog. The argument being in the image, the record and the
# kernel is not enough: ul113 printed the boot echo `piano-restart-failover: a restart that is still here 120 s later` and then
# parked at 02:15 without a single arm line, so the only evidence that counts is the restart printing `armed for the ...`
# (docs/results-2026-12-05-ul113-did-read-its-restart-budget-and-still-parked-without-an-arm-line-what-the-console-actually-says.md).
# The cold legs print what the console said (cold-boot-round.ps1), and a MISSING there is a claim, not a gap.
$budgetRows = GrabFiles ('logs\*' + $Stem + '*.log') 'restart budget: '
$blast = $budgetRows | Select-Object -Last 1
$bst = 'missing'
if ($blast -and $blast -notmatch 'MISSING') { $bst = 'PASS' } elseif ($blast) { $bst = 'FAIL' }
Add 'the restart carries its own watchdog budget' $bst @($blast)
$guard = GrabFiles ('logs\*' + $Stem + '*.log') 'machdep.piano_boot_guard|healthy after'
if ($guard) { Add 'boot verdict provenance' 'evidence' $guard } else { Add 'boot verdict provenance' 'weak (boottime only)' $null }

# A restart asked for from macOS: k27 0130 carries the restart reason with it and 0131 ends one that stops on its own way. The leg's
# own tally is the verdict, and the try lines say which kind of failure it was (parked / never completed / back only at the deadline).
$nrFiles = @(Get-ChildItem -Path 'logs\*-normal-restart.log' -ErrorAction SilentlyContinue | Sort-Object LastWriteTime -Descending)
$nrState = 'missing'; $nrEvidence = @()
if ($nrFiles) {
  $nrLog = $nrFiles[0].FullName
  $tl = @(Select-String -Path $nrLog -Pattern 'tally: pass=')
  $nrTally = if ($tl) { ($tl[-1].Line.Trim() -replace '^\d\d:\d\d:\d\d \| ', '') } else { '' }
  $nrState = 'evidence'
  if (-not $nrTally) { $nrState = 'missing' }
  elseif ($nrTally -match 'pass=(\d+) parked=(\d+) restart-hangs=(\d+) fail=(\d+)') {
    $nrTally = $nrTally -replace 'fail=', 'failover=0 fail='
    if ([int]$Matches[1] -gt 0 -and [int]$Matches[2] -eq 0 -and [int]$Matches[3] -eq 0 -and [int]$Matches[4] -eq 0 -and [int]$Matches[5] -eq 0) { $nrState = 'PASS' } else { $nrState = 'FAIL' }
  }
  $nrEvidence = @($nrTally, ($nrFiles[0].Name + ' ' + $nrFiles[0].LastWriteTime.ToString('MM-dd HH:mm')))
  $nrEvidence += @(Select-String -Path $nrLog -Pattern 'try \d+ : ' | ForEach-Object { $_.Line.Trim() -replace '^\d\d:\d\d:\d\d \| ', '' })
}
Add 'a restart asked for from macOS comes back on its own' $nrState $nrEvidence
# The upstream defect that normal restarts report a Halt/Restart timeout: our own console logs are the evidence either way.
# Only the last two days of captures, so the pass stays cheap as the log pile grows.
$recent = @(Get-ChildItem (Join-Path $D 'logs\usb-console\*.log') -ErrorAction SilentlyContinue | Where-Object { $_.LastWriteTime -gt (Get-Date).AddDays(-2) } | Select-Object -First 60)
$halt = @()
if ($recent.Count -gt 0) { $halt = @(Select-String -Path $recent.FullName -Pattern 'Restart Timed Out', 'Halt Timed Out' -ErrorAction SilentlyContinue | ForEach-Object { $_.Filename + ': ' + $_.Line.Trim() }) }
if ($halt.Count -gt 0) { Add 'restart without the upstream Halt/Restart timeout' 'see quotes' $halt }
else { Add 'restart without the upstream Halt/Restart timeout' 'PASS' (@('no such line in ' + $recent.Count + ' console captures from the last two days')) }

# Data read-back across reboots: marker read-backs and the expectation lists that were carried.
$mk = GrabFiles ('logs\android-rounds\*' + $Stem + '*.md') 'intact: [0-9a-f]{32}'
$mk += GrabFiles ('logs\*' + $Stem + '*.log') 'marker [0-9a-f]{16,64} read back|read back byte|census exit='
if ($mk) { Add 'Data read-back across reboots' 'evidence' $mk } else { Add 'Data read-back across reboots' 'missing' $null }

# Two round trips between macOS and HyperOS, with the slot bits recorded before the flash and HyperOS identity after.
$sw = GrabFiles $Any 'target check exit code'
# One row per switch leg, keyed by the marker the leg carries. The newest file for that marker is the verdict: re-running a
# leg whose attempt the bench lost (the cable loss at 09:52 on 2026-11-30) then replaces it, instead of leaving a stale FAIL
# next to the pass, and the row says how many attempts it stands on.
$legs = @{}
foreach ($f in @(Get-ChildItem -Path $Any -ErrorAction SilentlyContinue | Sort-Object Name -Descending)) {
  if ($f.Name -match 'to-(android|macos)-(.+)\.md$') {
    $who = if ($Matches[1] -eq 'android') { 'switch to HyperOS' } else { 'switch to macOS' }
    $key = $Matches[2]
  } else { $who = 'switch'; $key = $f.Name }
  if (-not $legs.ContainsKey($key)) { $legs[$key] = @(($who), (New-Object Collections.ArrayList)) }
  [void]$legs[$key][1].Add($f)
}
foreach ($key in ($legs.Keys | Sort-Object)) {
  $fs = $legs[$key][1]
  $verdict = (Grab $fs[0].FullName 'target check exit code')
  $slot = (Grab $fs[0].FullName 'slot a: successful=')
  $state = if ($verdict -match 'PASS') { 'PASS' } elseif ($verdict) { 'FAIL' } else { 'missing' }
  $extra = @()
  if ($fs.Count -gt 1) { $extra = @('newest of ' + $fs.Count + ' attempts, superseded: ' + (($fs | Select-Object -Skip 1 | ForEach-Object { $_.Name }) -join ', ')) }
  Add ($legs[$key][0] + ' (' + $key + ')') $state (@($verdict) + @($slot) + $extra)
}
# The objective names a shape (two PC-side round trips, and the same switch taken on the tablet itself), and a table built
# only from files it found can drop that requirement without ever saying so. Both halves are asserted here: the PC-side shape
# gets its row when no prefix supplied one, and the tablet-menu legs get rows graded from their own logs.
foreach ($n in @('-sw1-android', '-sw1-macos', '-sw2-android', '-sw2-macos')) {
  if ($legs.Keys | Where-Object { $_ -like ('*' + $n) }) { continue }
  $to = if ($n -like '*android') { 'HyperOS' } else { 'macOS' }
  Add ('switch to ' + $to + ' from the PC (' + $Prefixes[0] + $n + ')') 'missing' @('no logs\switch-rounds\*-' + $Prefixes[0] + $n + '-*.md; overnight-suite runs two round trips with switch-round.ps1')
}
# Not $d: PowerShell names are case-insensitive, and a loop variable called $d wipes the repo root in $D - which is how the
  # skin-feed row reported no captures at all while four of them sat in logs\usb-console (2026-12-06 23:2x).
foreach ($dvPair in @(@('android', 'HyperOS'), @('macos', 'macOS'))) {
  $dirn = $dvPair[0]
  # Not $row: that is the accumulator Add() appends to, and naming a loop variable after it wipes every row added so far.
  $dvRow = 'switch to ' + $dvPair[1] + ' on the tablet menu'
  $dvs = @(Get-ChildItem ('logs\device-switch-*-' + $dirn + '-*.log') -ErrorAction SilentlyContinue | Where-Object { $_.Name -match $Alt })
  if (-not $dvs) { Add $dvRow 'missing' @('run tooling/native/device-switch-round.ps1 -Direction ' + $dirn + ' -Tag ' + $Prefixes[0] + 'dv1 (overnight-suite runs one round trip)'); continue }
  $dvf = $dvs | Sort-Object LastWriteTime -Descending | Select-Object -First 1
  $dvt2 = (Read-Safe $dvf.FullName)
  $dvbad = ([regex]::Matches($dvt2, 'FAIL:')).Count
  $dvdone = ($dvt2 -match '\| done')
  $dvstate = if ($dvdone -and $dvbad -eq 0) { 'PASS' } elseif ($dvbad) { 'FAIL' } else { 'missing' }
  $dvev = @($dvf.Name + ' (' + $dvs.Count + ' log(s) for this direction)')
  foreach ($pat in @('marker written', 'read back', 'boot_completed=', 'prop ro.build.version.incremental')) {
    $hit = @([regex]::Matches($dvt2, ('(?m)^.*' + [regex]::Escape($pat) + '.*$')) | ForEach-Object { $_.Value.Trim() })
    if ($hit) { $dvev += ($hit[-1] -replace '^.*? \| ', '') }
  }
  if ($dirn -eq 'macos') {
    # The round trip is only worth what the file it carried is worth: the marker written on macOS before the switch has to
    # come back with the same digest after HyperOS has had the tablet.
    # The writer half lives in the opposite direction's log, and $dvs only ever holds this direction's files, so the
    # pair was unreachable and the row graded the boot while saying nothing about the file (ul145-dv1 07:02 on
    # 2026-12-07). Take the newest android log that finished no later than this macos round: that is the round
    # which carried the file.
    $wsrc = @(Get-ChildItem ('logs\device-switch-*-android-*.log') -ErrorAction SilentlyContinue |
      Where-Object { $_.Name -match $Alt -and $_.LastWriteTime -le $dvf.LastWriteTime } | Sort-Object LastWriteTime -Descending)
    $wrote = @()
    if ($wsrc) { $wrote = @([regex]::Matches((Read-Safe $wsrc[0].FullName), '(?m)^.*marker written: ([0-9a-f]{32}).*$') | ForEach-Object { $_.Groups[1].Value }) }
    $back = @([regex]::Matches($dvt2, '(?m)^.*read back .*?: ([0-9a-f]{32}).*$') | ForEach-Object { $_.Groups[1].Value })
    if ($wrote -and $back) {
      $dvstate = if ($wrote[-1] -eq $back[-1]) { 'PASS' } else { 'FAIL' }
      $dvev += ('marker digest ' + $wrote[-1].Substring(0, 8) + ' written in ' + $wsrc[0].Name + ', ' + $back[-1].Substring(0, 8) + ' read back')
    } else { $dvev += 'no marker digest pair to compare, so this row grades the boot, not the write' }
  }
  Add $dvRow $dvstate $dvev
}

# The pointer's own lane: a glyph that never reaches the DPU cursor stage is answered with a whole-panel copy on every move
# (docs/results-2026-12-08-the-pointer-glyph-never-reaches-the-dpus-cursor-stage-*), so this row grades plane_moves and not a boot.
$cps = @(Get-ChildItem 'logs\cursor-plane-*.log' -ErrorAction SilentlyContinue | Where-Object { $_.Name -match $Alt } | Sort-Object LastWriteTime -Descending)
if (-not $cps) { Add 'pointer on its own cursor plane' 'missing' @('run tooling/native/cursor-plane-round.ps1 -Tag ' + $Prefixes[0] + 'cp1 (board-window-suite runs it as the cursor-plane leg)') }
else {
  $cpt = Read-Safe $cps[0].FullName
  $cpstate = if ($cpt -match 'VERDICT: PASS') { 'PASS' } elseif ($cpt -match 'VERDICT: PARTIAL') { 'evidence' } else { 'FAIL' }
  $cpev = @($cps[0].Name)
  foreach ($pat in @('pointer moved', 'refusals now')) {
    $hit = @([regex]::Matches($cpt, ('(?m)^.*' + $pat + '.*$')) | ForEach-Object { $_.Value.Trim() -replace '^.*? \| ', '' })
    if ($hit) { $cpev += $hit[-1] }
  }
  Add 'pointer on its own cursor plane' $cpstate $cpev
}

$and = GrabFiles ('logs\android-rounds\' + $Stem + '*.md') 'boot_completed|OS3\.0\.309\.0\.WPYCNXM|slot_suffix'
if ($and) { Add 'HyperOS still boots and is the same build' 'evidence' $and } else { Add 'HyperOS still boots and is the same build' 'missing' $null }

# Normal reboot and the PMIC hard reset during a write.
# DONE-HARDRESET is printed only after the board came back and every marker read back intact, so it is the verdict; a round that
# stopped at FAIL-n is a failed attempt and is quoted as FAIL instead of counting as evidence because the log contains a line.
$hardDone = GrabFiles ('logs\' + $Stem + '*-hard.log') 'DONE-HARDRESET'
$hard = GrabFiles ('logs\' + $Stem + '*-hard.log') 'post:|restart reason:|FAIL-|markers:|writer after reset'
if ($hardDone) { Add 'hard reset during a live write' 'PASS' (@($hardDone) + @($hard | Select-Object -Last 3)) }
elseif ($hard) { Add 'hard reset during a live write' 'FAIL' $hard }
else { Add 'hard reset during a live write' 'missing' $null }

# Daily instruments, including the two legs v2 asks for separately.
$daily = GrabFiles ('logs\' + $Stem + '*-daily.log') 'playback:|decode:|class A|audio spk|gpu:|data:|battery:|wi-fi:|presented cadence:'
if ($daily) { Add 'daily instruments' 'evidence' $daily } else { Add 'daily instruments' 'missing' $null }

# The touch axes. The configured flip says what the driver was told; the probe says what a finger measured on the glass.
# Only the measurement can pass this row, because the flip read as configured on every boot that the owner saw reversed.
$flip = GrabFiles ('logs\' + $Stem + '*-daily.log') 'touch flip configured:'
$cfgline = [string](@($flip | Select-Object -Last 1))
$liveFlip = [regex]::Match($cfgline, 'piano-touch-flip=([0-9a-z]+)').Groups[1].Value
# The boot the graded pass ran on, so a verdict taken days earlier cannot satisfy the axis row.
$bline = [string](@(GrabFiles ('logs\' + $Stem + '*-daily.log') 'touch boot: [0-9]+') | Select-Object -Last 1)
$liveBoot = [regex]::Match($bline, 'touch boot: (\d+)').Groups[1].Value
$axis = GrabFiles ('logs\' + $Stem + '*-daily.log') 'touch axis (ud|lr) measured:|touch axis (ud|lr): (FAIL|PASS)'
$astate = 'missing'; $av = @()
foreach ($ax in 'ud', 'lr') {
  $raw = Grab ('logs\touch-axis-' + $ax + '-live.json') '"state"\s*:\s*"(normal|reversed|inconclusive)"'
  $txt = ''
  if (Test-Path ('logs\touch-axis-' + $ax + '-live.json')) { $txt = (Get-Content ('logs\touch-axis-' + $ax + '-live.json') -Raw) }
  $mflip = if ($txt -match '"flip"\s*:\s*"([0-9a-z]+)"') { $Matches[1] } else { '' }
  $minj = [regex]::Match($txt, '"inject"\s*:\s*"([^"]+)"').Groups[1].Value
  $one = $ax + ' ' + [regex]::Match(($raw -join ' '), '"state"\s*:\s*"(\w+)"').Groups[1].Value + ' at ' + [regex]::Match($txt, '"at"\s*:\s*"([^"]+)"').Groups[1].Value + ' flip=' + $(if ($mflip) { $mflip } else { 'unrecorded' })
  if (-not $raw) { $av += ($one + ' -> never measured'); $astate = 'missing'; continue }
  if ($raw -match '"state"\s*:\s*"reversed"') { $av += ($one + ' -> reversed'); $astate = 'FAIL'; continue }
  if ($raw -notmatch '"state"\s*:\s*"normal"') { if ($astate -ne 'FAIL') { $astate = 'inconclusive' }; $av += ($one + ' -> inconclusive'); continue }
  if ($minj -and $minj -ne 'off' -and $minj -ne '0') { $astate = 'FAIL'; $av += ($one + ' -> the driver was playing scripted frames (piano-touch-inject=' + $minj + '), which measures nothing on the glass'); continue }
  if (-not $mflip) { $astate = 'FAIL'; $av += ($one + ' -> no recorded configuration'); continue }
  if ($liveFlip -and $mflip -ne $liveFlip) { $astate = 'FAIL'; $av += ($one + ' -> measured under ' + $mflip + ', this set runs ' + $liveFlip); continue }
  $jboot = [regex]::Match($txt, '"boot"\s*:\s*(\d+)').Groups[1].Value
  if (-not $jboot) { $astate = 'FAIL'; $av += ($one + ' -> recorded before verdicts carried their boot'); continue }
  if ($liveBoot -and $jboot -ne $liveBoot) { $astate = 'FAIL'; $av += ($one + ' -> measured on boot ' + $jboot + ', the graded boot is ' + $liveBoot); continue }
  $av += ($one + ' -> measured good under ' + $mflip + ' as configured')
  if ($astate -in @('missing', 'PASS')) { $astate = 'PASS' }
}
Add 'touch axes match the picture (ud and lr, on the configured flip)' $astate (@($av) + @($axis) + @($cfgline))
# The axes need a finger and scripted frames cannot stand in for one, so this is the unattended half of the same complaint: what
# the driver itself said about how it decodes this unit's glass (tooling/native/touch-flip-check.ps1). It does not replace the
# finger row above, but "the touch is upside down again" - which the owner has reported three times - becomes a named FAIL here
# without anyone standing at the panel.
$fc = GrabFiles ('logs\' + $Stem + '*-flipcheck.log') 'FLIPCHECK: (PASS|FAIL)'
# The last run of the check grades this row, not every FAIL the file system remembers: the instrument itself was fixed
# on 2026-12-07 (the orientation line never reached the on-board unified log, so every boot read FAIL), and a row that
# held the old FAILs forever would report the instrument, not the glass.
$fcLast = ($fc | Select-Object -Last 1)
if ($fcLast -match 'FLIPCHECK: FAIL') { Add 'the glass decodes Y reversed, as this unit is mounted' 'FAIL' @($fcLast) }
elseif ($fc) { Add 'the glass decodes Y reversed, as this unit is mounted' 'PASS' ($fc | Select-Object -Last 2) }
else { Add 'the glass decodes Y reversed, as this unit is mounted' 'missing' @('run tooling/native/touch-flip-check.ps1 -Tag ' + $Prefixes[0]) }
# Whether the driver got to the glass at all. The stage line is the machine-readable half of the touch row: a collection linked
# without the pinned panel images stops the driver at step 5, and the axis row above stayed 'missing' instead of saying so.
# Only the driver legs count here. The axis rows print their own touch: FAIL lines, and a left/right measurement
# missing used to drag this row down with it, which read as if the kext had never reached the glass.
$tlive = GrabFiles ('logs\' + $Stem + '*-daily.log') 'touch stage:|touch frames decoded:|touch: FAIL - (no PianoTouch|PianoTouch is|the driver stopped|stage 7 but)'
$tstate = 'missing'
$tstage = [regex]::Match(($tlive -join ' '), 'touch stage: (-?\d+)')
$tbad = [regex]::Match(($tlive -join ' '), 'touch: FAIL - (no PianoTouch|PianoTouch is|the driver stopped|stage 7 but)')
if ($tbad.Success) { $tstate = 'FAIL' }
elseif ($tstage.Success) {
  $tstagev = [long]$tstage.Groups[1].Value
  if ($tstagev -gt 2147483647) { $tstagev -= 4294967296 }
  if ($tstagev -ge 7) { $tstate = 'PASS' } else { $tstate = 'FAIL' }
}
Add 'touch driver reaches the glass (stage 7)' $tstate @($tlive)
# Whether a report from the glass reaches WindowServer. The stage row and the axis pair both said nothing about the owner's
# "the finger does nothing at all": one stops at the driver, the other needs two measured slides, and a boot where the pointer
# never moves fails neither of them. This row is the daily-checks liveness leg, and a NOTE (the pointer moved with the glass at
# rest) stays 'missing' on purpose - something else drove the pointer, which is not proof about the panel.
$plines = @(GrabFiles ('logs\' + $Stem + '*-daily.log') 'touch pointer liveness: (PASS|FAIL|NOTE)')
$pstate = 'missing'
$plast = $plines | Select-Object -Last 1
if ($plast -match 'liveness: PASS') { $pstate = 'PASS' } elseif ($plast -match 'liveness: FAIL') { $pstate = 'FAIL' }elseif ($plast -match 'liveness: NOTE') {
  # A NOTE means the machine could not grade the pointer because nothing was moving on the glass. A finger verdict - the owner's
  # hand or a measured slide - with the driver at stage 7 is the evidence that NOTE is waiting for, so take the newest one.
  $fv = ''
  foreach ($cand in (Get-ChildItem (Join-Path (Get-Location) 'logs\touch-axis-*.json') -EA SilentlyContinue | Sort-Object LastWriteTime -Desc)) {
    $j = $null; try { $j = Get-Content $cand.FullName -Raw | ConvertFrom-Json } catch { continue }
    if ($liveBoot -and [string]$j.boot -ne $liveBoot) { continue }
    if ($j.state -eq 'normal' -and [int]$j.stage -ge 7 -and $j.method -and $j.method -ne 'cursor-report') { $fv = $cand.Name + ' (' + $j.method + ') at ' + $j.at; break }
  }
  if ($fv) { $pstate = 'PASS'; $plines = @($plines) + ('finger verdict: ' + $fv) }
}
Add 'a report from the glass moves the pointer' $pstate @($plines)
# The owner's bilibili report of 2026-12-04 asks two things that only the panel and the wire can answer: whether the page's
# own bars reach the panel while it holds them up (in a window and in real fullscreen), and whether the sound is still there
# after a few real fullscreen transitions. Both legs run inside tooling/native/daily-checks.ps1 (-Pulse and -Fullscreen), so
# the row reads the instrument's own verdict rather than a line that merely proves the pass got that far.
foreach ($shape in @('windowed','fullscreen')) {
  $cl = @(GrabFiles ('logs\' + $Stem + '*-daily.log') ('controls over the clip \' + $shape))
  $last = $cl | Select-Object -Last 1
  $cs = 'missing'
  if ($last -match 'verdict: PASS') { $cs = 'PASS' } elseif ($last -match 'verdict: (PARTIAL|FAIL|UNKNOWN)') { $cs = 'FAIL' }
  Add ('the page keeps its own bars over the clip (' + $shape + ')') $cs @($cl | Select-Object -Last 2)
}
# The page's own element fullscreen, pressed on the glass in Safari: the round is what the owner reported, and it reads the
# DPU's presentation counter per second through every transition, so the choppiness and the mute are both quoted, not remembered.
$ef = @(GrabFiles ('logs\' + $Stem + '*-efsround.log') 'done: |round: |the sound died on press')
$eef = @($ef | Where-Object { $_ -notmatch 'SKIPPED' })
$elast = $eef | Select-Object -Last 1
$es = 'missing'
if ($elast -match 'done: PASS') { $es = 'PASS' } elseif ($elast -match 'done: FAIL') { $es = 'FAIL' }
Add 'the real page survives its own fullscreen presses' $es @($eef | Select-Object -Last 3)

# And which decoder that page was churning. The inventory line and the decline line come from the same driver, so this row
# separates "the display path is slow" from "the page asked for HEVC and got the software decoder".
$vp = @(GrabFiles ('logs\' + $Stem + '*-efsround.log') 'video codec path: ')
$vplast = $vp | Select-Object -Last 1
$vs = Grade-VideoRow $vplast
Add 'the page video is decoded natively, not by the software decoder' $vs @($vp | Select-Object -Last 2)

# Whether a control's alpha survives compositing, as a coverage ratio and an exponent rather than as a complaint about glass.
# Whether the governor was even allowed to raise the clocks on this boot. A board temperature that stops moving reads as
# stale, the hard branch pins the Adreno at 160 MHz, and every frame and clock row measured afterwards is the governor's
# number rather than the display path's (docs/results-2026-11-29-the-thermal-adc-period-was-holding-the-gpu-at-160-mhz.md).
$tf = @(GrabFiles ('logs\' + $Stem + '*-thermalfeed.log') 'thermal feed: ')
$tflast = $tf | Select-Object -Last 1
$tfs = 'missing'
if ($tflast -match 'verdict: PASS') { $tfs = 'PASS' } elseif ($tflast -match 'verdict: FAIL') { $tfs = 'FAIL' }
Add 'the GPU kept its thermal feed, so its clocks on this boot are real' $tfs @($tf | Select-Object -Last 2)

# The same stall seen from the sampler itself, which is the half the row above cannot say: whether the ADC loop is sitting between
# rounds or inside one conversion, and on which channel. The line comes from PianoThermal's 30 s report (PianoThermal.cpp), and a
# boot where it never printed is a boot where the feed was alive; a boot without any capture says nothing, so that stays missing.
$adcc = @(Unique-Files @(Get-ChildItem -Path (Expand-Stems (((Join-Path $D 'logs\usb-console') + '\') + $Stem + '*-com.log')) -ErrorAction SilentlyContinue))
$adcstall = @()
if ($adcc.Count -gt 0) { $adcstall = @(Select-String -Path $adcc.FullName -Pattern 'adc: no phase change for' -ErrorAction SilentlyContinue | ForEach-Object { $_.Filename + ': ' + $_.Line.Trim() }) }
if ($adcstall.Count -gt 0) { Add 'the skin feed kept rounding all boot' 'see quotes' $adcstall }
elseif ($adcc.Count -gt 0) { Add 'the skin feed kept rounding all boot' 'PASS' @('no stall line in ' + $adcc.Count + ' captures from this set; only a kernel from acd24c7a on can print it, so a set older than that passes for the wrong reason') }
else { Add 'the skin feed kept rounding all boot' 'missing' @('no ' + $Stem + '*-com.log under ' + (Join-Path $D 'logs\usb-console') + '; looked from ' + (Get-Location).Path + '; ' + (Get-ChildItem -Path (Join-Path $D 'logs\usb-console') -EA SilentlyContinue).Count + ' files there): this boot never said anything about its ADC loop') }

$rc = @(GrabFiles ('logs\' + $Stem + '*-daily.log') 'control alpha coverage: ')
$rlast = $rc | Select-Object -Last 1
$rs = 'missing'
if ($rlast -match 'verdict: PASS') { $rs = 'PASS' } elseif ($rlast -match 'verdict: (PARTIAL|FAIL)') { $rs = 'FAIL' }
Add 'a control shows the alpha the page asked for' $rs @($rc | Select-Object -Last 2)

# And whether a bar survives the shape the reported page actually uses: a clip handed to the video stack through MediaSource.
# A bar that lives over a plain file and dies over a stream is the video path taking the panel, not a control that asked for
# alpha 0 and got it, so the two rows together say which of the two the owner is looking at.
$sc = @(GrabFiles ('logs\' + $Stem + '*-daily.log') 'streamed clip arm: ')
# A later pass that did not ask for the leg prints "not asked for" and lands last, which used to erase
# the round that ran it (ul145 07:17 PASS erased by ul145c 07:59). Grade the rounds that ran, as the
# cadence rows already do.
$sc = @($sc | Where-Object { $_ -notmatch 'not asked for|SKIPPED' })
$slast = $sc | Select-Object -Last 1
$ss = 'missing'
if ($slast -match 'streamed clip: PASS') { $ss = 'PASS' } elseif ($slast -match 'streamed clip: FAIL') { $ss = 'FAIL' }
Add 'a bar over a streamed clip reaches the panel too' $ss @($sc | Select-Object -Last 2)

# The reported page, its own bar, its own fullscreen: the round drives bilibili's player with the page's own control and grades the
# panel where the page says its icon is, against the other icons of the same bar. A bar that arrives without the reported icon and
# a bar that never arrives at all are different bugs, and the two arms (a window, and element fullscreen) say which one this is.
foreach ($arm in @('window', 'element fullscreen')) {
  $pb = @(GrabFiles ('logs\' + $Stem + '*-daily.log') ('page bar on the panel \(' + [regex]::Escape($arm) + '\): '))
  # Same reason: a pass that never asked for -Controls must not erase the verdict of the pass that ran the arm.
  $pb = @($pb | Where-Object { $_ -notmatch 'not asked for|SKIPPED' })
  $plast2 = $pb | Select-Object -Last 1
  $pstate2 = 'missing'
  if ($plast2 -match [regex]::Escape('page bar on the panel (' + $arm + '): PASS')) { $pstate2 = 'PASS' }
  elseif ($plast2 -match [regex]::Escape('page bar on the panel (' + $arm + '): FAIL')) { $pstate2 = 'FAIL' }
  Add ('the page raises its own bar on the panel (' + $arm + ')') $pstate2 @($pb | Select-Object -Last 2)
}

$al = @(GrabFiles ('logs\' + $Stem + '*-daily.log') 'fullscreen leg sound: ')
$arun = @($al | Where-Object { $_ -notmatch 'not asked for|SKIPPED|never read' })
$alast = $arun | Select-Object -Last 1
$aus = 'missing'
if ($alast -match 'sound: PASS') { $aus = 'PASS' } elseif ($alast -match 'sound: FAIL') { $aus = 'FAIL' }
Add 'sound survives the real fullscreen churn' $aus @($arun | Select-Object -Last 2)

# ... and which side of the wire a silence sits on, from the driver's own counters across the same churn. The owner's report is a
# picture that keeps moving with the sound gone, and the two causes - the page let go of its stream, or our worker stopped being
# fed - are not separable by ear. The leg brackets the churn with two reads of liveSummary
# (package/PianoAudio/AudioDsp.cpp:299) and prints the periods-with-sound delta, so this row quotes that rather than a guess
# about glass, and a round that never got the read is 'missing' instead of a silent pass.
$fdb = @(GrabFiles ('logs\' + $Stem + '*-daily.log') 'fullscreen leg feed: ')
$fdrun = @($fdb | Where-Object { $_ -notmatch 'not asked for|SKIPPED|never read' })
$fdlast = $fdrun | Select-Object -Last 1
$fds = 'missing'
if ($fdlast -match 'audio feed: PASS') { $fds = 'PASS' } elseif ($fdlast -match 'audio feed: FAIL') { $fds = 'FAIL' }
Add 'the driver keeps feeding the speaker through the churn' $fds @($fdrun | Select-Object -Last 2)

# ... and when the churn does lose the sound, the leg has to name the side instead of leaving it to the ear: the driver's own
# stop reason, and whether a brand-new stream can still start. A churn that never lost the sound passes this row; a silence
# whose cause never arrived is `missing`, because no fix can be judged from it.
$sc = @(GrabFiles ('logs\' + $Stem + '*-daily.log') 'fullscreen leg silence cause: ')
$sclast = $sc | Select-Object -Last 1
$scs = 'missing'
if ($sclast -match 'silence cause: none') { $scs = 'PASS' } elseif ($sclast -match 'silence cause: FAIL') { $scs = 'FAIL' }
Add 'a silence names the side that went quiet' $scs @($sc | Select-Object -Last 2)

# --- the guard verdict verdict ---
# Which side a silence sits on, in the driver's own words. liveSummary appends the guard's state, adg_reason's text when the
# guard is off, how many charger blips were held and the sleep-contract flag (package/PianoAudio/AudioDsp.cpp), and the rounds
# print that line as `live text: `. The owner's report is a picture that keeps moving while the sound is gone, which on its own
# proves only that the page stopped asking; this row is the other half - whether we muted the boot first.
function GuardVerdict([string[]]$lines) {
  $run = @($lines | Where-Object { $_ -match '; guard (run|wait)\b' })
  $off = @($lines | Where-Object { $_ -match '; guard off: ' })
  $none = @($lines | Where-Object { $_ -match '; guard none\b' })
  $held = @($lines | Where-Object { $_ -match 'charger blips held [1-9]' })
  if ($off) { return [pscustomobject]@{ State = 'FAIL'; Why = ('the driver muted this boot: ' + (($off | Select-Object -Last 1) -replace '^.*?guard off: ', '')) } }
  if ($run) {
    $n = ('the driver answered with its own guard state ' + $run.Count + ' time(s)')
    if ($held) { $n += (', holding through ' + ([regex]::Match(($held | Select-Object -Last 1), 'charger blips held (\d+)').Groups[1].Value) + ' charger blip(s)') }
    return [pscustomobject]@{ State = 'PASS'; Why = $n }
  }
  if ($none) { return [pscustomobject]@{ State = 'missing'; Why = 'the live path carries no guard at all (guard none): nothing on this line can name a side' } }
  if ($lines) { return [pscustomobject]@{ State = 'missing'; Why = ($lines.Count.ToString() + ' line(s) read, none with a guard state: this PianoAudio predates the verdict line') } }
  return [pscustomobject]@{ State = 'missing'; Why = 'the rounds never read the live summary: 0 line(s)' }
}
# --- end of the guard verdict verdict ---
# --- what the unit itself says it carries ---
# Before a row can blame a fix, the board has to be running that fix. set-carriers asks the unit for the line each fix makes
# its driver print (and the argument that arms it), so a FAIL below is a verdict about code that is actually there and not
# about a set that predates the patch. PRESENT passes, an arm nobody installed is not asked for, and a NOT CARRIED with its
# argument on the line is the code missing from what is running.
$carNames = [ordered]@{
  'audio-guard-verdict' = 'the driver names which side of the line a silence is on';
  'audio-charger-hold'  = 'a charger-domain blip holds the stream instead of muting for the rest of the boot';
  'damage-copies-off'   = 'the whole-frame recomposition code is in the bytes (the arm itself is forbidden: it answered the controls question negatively on 2026-12-05)'
}
foreach ($cid in $carNames.Keys) {
  $cl = @(GrabFiles ('logs\' + $Stem + '*-carriers.log') ('carrier ' + $cid + ': '))
  if (-not $cl) { Add $carNames[$cid] 'missing' @('run tooling/native/set-carriers.ps1 -Tag ' + $Prefixes[0]); continue }
  $last = ($cl | Select-Object -Last 1)
  $cst = ([regex]::Match($last, ('carrier ' + $cid + ': ([A-Z][A-Z ]*) \|'))).Groups[1].Value.Trim()
  $map = @{ 'PRESENT' = 'PASS'; 'NOT ARMED' = 'not asked for'; 'NOT CARRIED' = 'FAIL'; 'READ FAILED' = 'FAIL'; 'UNREACHABLE' = 'missing'; 'NOT RECORDED' = 'weak (the argument sits past the clip)' }
  $rowState = if ($map.ContainsKey($cst)) { $map[$cst] } else { 'missing' }
  Add $carNames[$cid] $rowState @(($last -replace '\s+', ' '))
}
# --- end of the carrier reads ---

# --- the image, graded before the cable ---
# A carrier is read off a running board, so a board that never came back tells you nothing about the image you are about to
# flash. esp-write-round grades the ESP's own bytes before it writes them and refuses on FAIL-0d; this row is that verdict in
# the table, because "the sound fix walked off a rebuild" is a fact about an image, not about a boot.
$ic = @(GrabFiles ('logs\' + $Stem + '*-flash.log') 'image carrier ')
if (-not $ic) { Add 'the flashed image carries the graded fixes' 'missing' @('run tooling/k273/check-image-carriers.py out/persistent/<ESP>.img') }
else {
  $imiss = @($ic | Where-Object { $_ -match ': MISSING ' })
  $icarry = @($ic | Where-Object { $_ -match ': CARRIED ' })
  $istate = if ($imiss) { 'FAIL' } elseif ($icarry) { 'PASS' } else { 'missing' }
  $ievid = @(($imiss + $icarry) | Select-Object -Last 3)
  Add 'the flashed image carries the graded fixes' $istate $ievid
}

# The churn's frames have a path, and one boot can show both of them: the round writes the switch, presses, and puts it back.
$fr = @(GrabFiles ('logs\' + $Stem + '*-efsround.log') 'flip-lossless A/B \(rate\):')
if (-not $fr) { Add 'the fullscreen churn keeps its frames on the flip path' 'missing' @('run tooling/native/element-fullscreen-round.ps1 -FlipAB (one boot, two arms, no rebuild)') }
else { $frl = $fr | Select-Object -Last 1; Add 'the fullscreen churn keeps its frames on the flip path' (Grade-FlipRow $frl) @($frl) }

# The same shape for the arguments: the writer logs the approved-set verdict before it writes, and a dropped knob is a fact
# about the image, not about the boot that followed it.
$da = @(GrabFiles ('logs\' + $Stem + '*-flash.log') 'daily-args: ')
if (-not $da) { Add 'the flashed image carries the approved daily arguments' 'missing' @('run tooling/k273/check-daily-args.py out/persistent/<ESP>.json') }
else {
  $dlast = ($da | Select-Object -Last 1)
  $dstate = if ($dlast -match 'MISSING') { 'FAIL' } elseif ($dlast -match 'PASS') { 'PASS' } else { 'missing' }
  Add 'the flashed image carries the approved daily arguments' $dstate @($dlast)
}
$gvlines = @(GrabFiles ('logs\' + $Stem + '*.log') 'live text: |the driver at the stop: ')
$gv = GuardVerdict $gvlines
Add 'the driver names the side a silence sits on' $gv.State (@($gv.Why) + @($gvlines | Select-Object -Last 2))

foreach ($one in @(@('single-frame hardware decode', 'decode:'), @('continuous on-screen playback', 'playback:'), @('class A / passd policy', 'class A'), @('audio state', 'audio spk|audio after loop'), @('presented cadence while animating', 'presented cadence:|cadence: FAIL'))) {
  $hit = GrabFiles ('logs\' + $Stem + '*-daily.log') $one[1]
  # A line saying the leg was not asked for, or was skipped outside the audio window, proves the pass reached that point, not
  # that the leg ran; the quiet-hours skip and the -Audio switch both leave such lines behind.
  $ran = @($hit | Where-Object { $_ -notmatch 'not asked for|SKIPPED|no probe on the unit' })
  if ($one[0] -eq 'presented cadence while animating') {
    # The instrument's own verdict line is the row: the cadence number is only interesting because the leg knows the good shape
    # (docs/results-2026-12-02-the-desktop-composes-at-120-hz-and-only-a-saturating-windowserver-pulls-it-to-58.md), so a FAIL there
    # must not be smoothed into 'evidence' by the fact that the probe also printed a line.
    $cfail = @($hit | Where-Object { $_ -match 'cadence: FAIL' })
    if ($cfail) { Add $one[0] 'FAIL' (@($ran) + $cfail); continue }
  }
  if (-not $hit) { Add $one[0] 'missing' $null }
  elseif (-not $ran) { Add $one[0] 'not run' $hit }
  else { Add $one[0] 'evidence' $ran }
}

# The animation the owner called choppy, as frames rather than an impression: the harness's 100 ms buckets against the
# machine's own refresh (so 12 at 120 Hz, 6 on the build Mac) and the ask-to-notification span of each transition. A bucket
# at zero is a tenth of a second in which the panel showed nothing, which is the thing being complained about.
$anim = @(GrabFiles ('logs\' + $Stem + '*fsleg*.log') 'animation buckets:|^.*animation: |page took fullscreen|hops over ')
$agood = @($anim | Where-Object { $_ -match 'animation buckets: \d+ profiles, \d+ with a stall, 0 blanked the panel' })
$abad = @($anim | Where-Object { $_ -match 'animation buckets: .* [1-9]\d* blanked the panel' })
if ($abad) { Add 'the fullscreen animation never blanks the panel' 'FAIL' (@($agood) + $abad) }
elseif ($agood) { Add 'the fullscreen animation never blanks the panel' 'PASS' ($agood | Select-Object -Last 2) }
else { Add 'the fullscreen animation never blanks the panel' 'missing' ($anim | Select-Object -Last 2) }
# A silence that heals is a stream nobody reopened; a silence that holds until a reboot is a mute latched on this side.
# The two are different bugs with different fixes, so the round's own `heal:` line is what this row grades.
$hl = @(GrabFiles ('logs\' + $Stem + '*-churn.log') 'heal: ')
$hstill = @($hl | Where-Object { $_ -match 'heal: none in' })
$hback = @($hl | Where-Object { $_ -match 'heal: healed in' })
if ($hstill) { Add 'a silence after a fullscreen stop does not hold for the boot' 'FAIL' (@($hback) + $hstill) }
elseif ($hback) { Add 'a silence after a fullscreen stop does not hold for the boot' 'PASS' ($hback | Select-Object -Last 2) }
else { Add 'a silence after a fullscreen stop does not hold for the boot' 'missing' @('run tooling/native/fullscreen-audio-round.ps1 -Tag ' + $Prefixes[0] + ' (the owner' + [char]39 + 's 09:00-22:00 window)') }
# The owner's second report of the same symptom (sound dies after a few fullscreen transitions) was this latch: a late stop is
# the live thread failing to refill a period within 250 ms, which is exactly what a compositor-hogging window animation does, and
# the counter used to be a lifetime. The driver now prints both numbers, so the row reads the driver's own words: a latch during
# the pass is the bug, a run that stays under three with the sound back is the rule working.
$ls = @(GrabFiles ('logs\' + $Stem + '*.log') 'late stops')
$latch = @($ls | Where-Object { $_ -match 'late stops in a row' })
$runs = @($ls | Where-Object { $_ -match 'late stops \d+ \((\d) in a row\)' })
if ($latch) { Add 'late stops are counted as a run, not a lifetime' 'FAIL' (@($runs) + $latch) }
elseif ($runs) { Add 'late stops are counted as a run, not a lifetime' 'PASS' ($runs | Select-Object -Last 2) }
else { Add 'late stops are counted as a run, not a lifetime' 'missing' @('no late stop recorded in this pass: run tooling/native/fullscreen-leg.ps1 (the owner' + [char]39 + 's 09:00-22:00 window) to churn the pump') }
# Whether backdrop-filter does anything at all on this machine, read off the panel: the page's plain tint against its
# blurred tint, each compared with the same rectangle of the unfiltered frame. The owner's bar leans on a frosted scrim; if
# the filter is a no-op here, that is why the icons have nothing behind them, and that is a different fix from a dropped layer.
$bd = @(GrabFiles ('logs\' + $Stem + '*-overlay.log') 'backdrop: ')
$bdpass = @($bd | Where-Object { $_ -match 'backdrop: PASS' })
$bdfail = @($bd | Where-Object { $_ -match 'backdrop: (FAIL|PARTIAL)' })
if ($bdfail) { Add 'backdrop-filter changes the pixels behind what asks for it' 'FAIL' (@($bdpass) + $bdfail) }
elseif ($bdpass) { Add 'backdrop-filter changes the pixels behind what asks for it' 'PASS' ($bdpass | Select-Object -Last 2) }
else { Add 'backdrop-filter changes the pixels behind what asks for it' 'missing' @('run tooling/native/overlay-controls-check.ps1 -Tag ' + $Prefixes[0] + ' -Backdrop') }
# The glass arm, because the owner suggested the effect and only a second arm can answer it: the same churn with Reduce
# Transparency on and off, compared profile by profile.
$gArm = @(GrabFiles ('logs\' + $Stem + '*-glass*-fsleg.log') 'animation buckets:|animation: ')
$gstill = @(GrabFiles ('logs\' + $Stem + '*-glass*-fsleg.log') 'glass arm did not land')
$gland = @(GrabFiles ('logs\' + $Stem + '*-glass*-fsleg.log') 'glass arm landed')
Add 'the same churn with the glass effect on and off' $(if ($gstill) { 'missing' } elseif ($gland) { 'evidence' } elseif ($gArm) { 'evidence' } else { 'missing' }) ((@($gArm | Select-Object -Last 3) + $gstill + $gland) | Select-Object -Last 4)
# The fence wait's own arm, because it is the one knob on the flip path a host can move without a reflash: legacy sleep versus
# the system-critical deadline sleep, same churn. A refused arm (no OID on this boot) is not evidence either way.
$fArm = @(GrabFiles ('logs\' + $Stem + '*-fence*-fsleg.log') 'animation: |animation buckets: ')
$fRef = @(GrabFiles ('logs\' + $Stem + '*-fence*-fsleg.log') 'fence arm refused')
Add 'the churn with the fence wait legacy and deadline-based' $(if ($fRef) { 'missing' } elseif ($fArm) { 'evidence' } else { 'missing' }) ((@($fArm | Select-Object -Last 2) + $fRef) | Select-Object -Last 3)
# 2026-12-04: the bar that only shows under the pointer has two delivery paths behind it, and the flip
# A/B says which one loses it. Correct pixels cannot depend on whether PianoDpu or the copier put the
# frame up, so both arms passing is the row and one arm failing names the path instead of the mood.
# --- the flip arm verdict
function FlipArm([string[]]$lines) {
  $out = [pscustomobject]@{ State = 'missing'; Why = 'no flip A/B line in this pass' }
  $arms = @($lines | Where-Object { $_ -match 'flip A/B \((flipped|copied)\): ' })
  if ($arms.Count -lt 2) { $out.Why = 'both arms have to report, flipped and copied; only ' + $arms.Count + ' did'; return $out }
  $bad = @($arms | Where-Object { $_ -notmatch ': PASS' })
  $gone = @($bad | Where-Object { $_ -match '\(flipped\)' })
  $out.State = 'PASS'; $out.Why = $arms.Count.ToString() + ' arms reported, neither lost the bar'
  if ($bad.Count) {
    $out.State = 'FAIL'
    if ($gone.Count) { $out.Why = 'the bar does not reach the panel while PianoDpu is flipping it, and the copy arm says where to look' }
    else { $out.Why = 'the flipped arm shows the bar and the copied arm does not, so the copier is the one losing it' }
  }
  return $out
}
# --- end of the flip arm verdict ---
$fArms = GrabFiles ('logs\' + $Stem + '*-daily.log') 'flip A/B '
$fArmV = FlipArm (@($fArms | ForEach-Object { ('' + $_ -replace '^\s*', '') }))
Add 'the page raises its own bar on the panel, flipped and copied' $fArmV.State (@($fArms | Select-Object -Last 2) + @($fArmV.Why))

# Legs that ended non-zero, whatever they were.
$bad = GrabFiles ('logs\' + $Stem + '-suite.log') 'exit=1|failures=[1-9]'
if ($bad) { Add 'legs that ended non-zero' 'see quotes' $bad } else { Add 'legs that ended non-zero' 'none' $null }
# The one door between Safari and the Adreno: our Metal plugin has to sit where a SANDBOXED helper may map it, and the pixels that
# depend on it are the ladder's 15 primitives. The owner's symptom was bilibili's control bar, which read transparent while a native
# app painted the same groups exactly (docs/results-2026-12-06-the-gpu-sandbox-was-the-one-door-between-safari-and-the-adreno.md).
$gv = GrabFiles ('logs\*' + $Stem + '*gpu-view*.log') 'verdict: (ok|FAIL)'
$gvState = 'missing'
if ($gv) { $gvState = if (($gv | Select-Object -Last 1) -match 'verdict: ok') { 'PASS' } else { 'FAIL' } }
Add 'Metal plugin mapped by a sandboxed helper (sheng-gpu-addon view)' $gvState $gv
$lad = GrabFiles ('logs\*' + $Stem + '*ink-ladder*.log') 'verdict: '
$ladState = 'missing'
if ($lad) { $ladState = if (($lad | Select-Object -Last 1) -match 'all 15 primitives') { 'PASS' } else { 'FAIL' } }
Add 'every web compositing primitive reaches the panel (15-cell ladder)' $ladState $lad
$wh = GrabFiles ('logs\*' + $Stem + '*widget-host*.log') 'verdict: '
# The row used to name WidgetRenderer, a process a stock Mac on 27.2.1 does not run either: on macOS the content host is
# the widget's own .appex, and what the glass has to show is a timeline. widget-host-check.ps1 reads the extension
# process, the supply service and the ink on the plate, and says NO SUPPLY / extension alive / content on the panel.
# Anything older than that reading is not evidence about this boot, so it reads as missing rather than as a FAIL.
$whState = 'missing'
if ($wh) {
  $whLast = ($wh | Select-Object -Last 1)
  if ($whLast -match 'extension alive and ink') { $whState = 'PASS' }
  elseif ($whLast -match 'NO CONTENT HOST') {
    $whState = 'missing'
    $wh = @('read before the content host was identified; re-run tooling/native/widget-host-check.ps1 -Tag ' + $Stem + '-widget')
  }
  else { $whState = 'FAIL' }
}
Add 'a desktop widget has a content host (its own extension, and ink on the plate)' $whState $wh

$v = AcceptanceVerdict $row
$L = @($L[0..3]) + @($v.Line, '') + @($L[4..($L.Count - 1)])
$L += $row
if ($chHits.Count -gt 0) {
  $miss = @($row | Where-Object { $_ -match ' \| missing \|' })
  $L += ('**blindness**: ' + $chHits.Count + ' blind channel probes' + $chSpan + '; ' + $miss.Count + ' row(s) read missing. A row inside that window ' +
         'was not measured, and is not a verdict on the tablet. Fix the channel (tooling/native/refresh-sshd-job.ps1) and re-run the pass.')
  $L += ''
}
$L += ''
Set-Content -Path $Out -Value $L -Encoding UTF8
Write-Output ($v.Line)
Write-Output ('wrote ' + $Out + ' (' + $row.Count + ' rows)')
$row | Where-Object { $c = @($_ -split ' \| '); $c.Count -ge 2 -and $c[1].Trim() -notin @('PASS', 'none', 'evidence') } | ForEach-Object { 'OPEN: ' + $_ }
if ($RequireGreen -and $v.Open -gt 0) { exit 4 }
