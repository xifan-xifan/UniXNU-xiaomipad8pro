# The unattended door (docs/boot-guard.md): a boot set built with piano-reset-after=<N> and piano-reset-to=bootloader comes
# back to ABL fastboot by itself, so the board no longer needs a hand on the power key. This is the other half of that pair:
# it sits on the wire and decides what happens on every arrival. With a pending image it writes that boot set; without one it
# simply reboots the installed system, which keeps the tablet cycling through macOS instead of parked at ABL.
#   tooling/native/door-loop.ps1                      # reboot whatever comes back, until the budget ends
#   echo ul126-fix.img > logs\door-pending.txt        # queue the next boot set (a leaf under out\persistent)
#   tooling/native/door-loop.ps1 -SelfTest            # grade the decisions with no wire, no board and no write
param([int]$Minutes = 720, [string]$Pending = 'logs\door-pending.txt', [string]$Unit = '7ccdd855',
      [string]$Tag = 'doorloop', [int]$PollSeconds = 20, [int]$MinGapSeconds = 90, [switch]$SelfTest)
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

# The whole decision, as a pure function, so it can be graded without a wire. A half-written pending file, an image that is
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
  return @{ action = 'flash'; why = 'queued ' + $leaf + '; written back: ' + $leaf; sha = $actualSha }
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
    @{ wire = 'e4a3f1c0 fastboot'; on = $false; pend = ''; exists = $false; actual = ''; due = $true; want = 'idle' }
  )
  $bad = 0
  foreach ($c in $cases) {
    $r = Select-DoorAction -wire $c.wire -unit $Unit -onWire $c.on -pendingText $c.pend -imageExists $c.exists -actualSha $c.actual -dueNow $c.due
    if ($r.action -ne $c.want) { $bad++; Write-Output ('door: FAIL wanted ' + $c.want + ', got ' + $r.action + ' (' + $r.why + ')') }
  }
  if ($bad) { Write-Output ('selftest: FAIL - ' + $bad + ' wrong verdict(s)'); exit 1 }
  Write-Output ('selftest: PASS - ' + $cases.Count + ' arrivals graded'); exit 0
}

function Read-Pending {
  if (-not (Test-Path $Pending)) { return '' }
  try { return ((Get-Content -Path $Pending -Raw) -replace "`r", '').Trim() } catch { L ('pending: unreadable: ' + $_.Exception.Message); return '' }
}

$end = (Get-Date).AddMinutes($Minutes)
$lastServe = (Get-Date).AddSeconds(-$MinGapSeconds - 5)
$served = 0
L ('door: watching ' + $Unit + ' in fastboot, budget ' + $Minutes + ' min, queue ' + $Pending)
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
    $pendingText = Read-Pending
    $leaf = ($pendingText -split '\s+')[0].Trim()
    if ($leaf) {
      $path = Join-Path 'out\persistent' $leaf
      $exists = Test-Path $path
      if ($exists) { $sha = (Get-FileHash -Path $path -Algorithm SHA256).Hash.ToLower() }
    }
  }
  $d = Select-DoorAction -wire $wire -unit $Unit -onWire $onWire -pendingText $pendingText -imageExists $exists -actualSha $sha -dueNow $due
  if ($d.action -eq 'idle') { Start-Sleep -Seconds $PollSeconds; continue }
  $lastServe = Get-Date
  $served++
  if ($d.action -eq 'hold') { L ('door: HOLD - ' + $d.why + ' (served ' + $served + ')'); Start-Sleep -Seconds $PollSeconds; continue }
  if ($d.action -eq 'reboot') {
    L ('door: arrival ' + $served + ': rebooting the installed system')
    (& $F reboot 2>&1 | Out-String).Trim() | ForEach-Object { L ('  fastboot reboot: ' + $_) }
    Start-Sleep -Seconds 10
    continue
  }
  L ('door: arrival ' + $served + ': writing ' + $leaf + ' (' + $d.sha + ')')
  & $PS -NoProfile -ExecutionPolicy Bypass -File tooling\native\esp-write-round.ps1 -ESP $leaf -Expect $d.sha -Tag ($Tag + ('-' + $served)) -FromAbl 2>&1 |
    ForEach-Object { L ('  ' + $_) }
  L ('  esp-write-round exit=' + $LASTEXITCODE)
  Move-Item -Path $Pending -Value ($Pending + '.served' + $served) -Force
  L ('  queue drained to ' + ($Pending + '.served' + $served))
  Start-Sleep -Seconds 10
}
L ('door: budget over after ' + $served + ' arrival(s)')

