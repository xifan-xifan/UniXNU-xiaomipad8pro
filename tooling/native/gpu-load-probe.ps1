# Grade what the GPU governor actually did, because "太卡了" has two opposite causes and only the clock history separates them:
# the governor holding the GPU at its floor because nobody voted above it (the work never reaches the GPU: composition or CPU),
# and the governor holding it at a ceiling it was given (thermal skin band, lpm, permit - a policy knob).
# Two ways in, because the board is not always reachable:
#   tooling/native/gpu-load-probe.ps1 -Seconds 60 -Run "open -a Safari https://www.bilibili.com"   # sample the sysctl over ssh
#   tooling/native/gpu-load-probe.ps1 -FromFile logs\usb-console\resident\com-1206-0201.log          # grade a console capture offline
#   tooling/native/gpu-load-probe.ps1 -SelfTest                                                     # the two parsers, no board
# The sysctl machdep.piano_gpu_state is read-only and carries one second's state:
#   at_us lvl mhz cap cap_mhz why bind want table band step ext skin_dC skin_ok raw_dC filt_dC xo_dC latched high
# The console line PianoA830 prints is the same state with names instead of codes (docs/drivers/gpu.md:569).
param([string]$Board='192.168.31.98',[int]$SshPort=2222,[int]$Seconds=30,[int]$IntervalMs=500,[string]$Run='',
      [string]$FromFile='',[string]$OutJson='',[switch]$SelfTest)
$ErrorActionPreference='Continue'
$D = Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
$KEY = Join-Path $D 'retained\backups\usb-dev-key\dev2'
$UKH = Join-Path $env:TEMP 'piano-known-hosts'
$SYSCTL_FIELDS = @('at_us','lvl','mhz','cap','cap_mhz','why','bind','want','table','band','step','ext','skin_dC','skin_ok','raw_dC','filt_dC','xo_dC','latched','high')
$FLOOR_MHZ = 222                       # the bin curve starts here (docs/drivers/gpu.md:563)

function Parse-ConsoleLine([string]$line) {
  # R3b LV at-us=5416652774 lvl=2 mhz=222 cap=13 cause=skinband raw=621 filt=619 skin=432 skin-ok=1 xo=483 acd=1 bind=skinband why=demand tab=1
  if ($line -notmatch 'R3b LV ') { return $null }
  $o = [pscustomobject]@{ at_us = ''; lvl = -1; mhz = -1; cap = -1; bind = ''; why = '' }   # pscustomobject, not a hashtable: Group-Object and Measure-Object do not see hashtable keys
  foreach ($w in ($line -split '\s+')) {
    if ($w -match '^at-us=(\d+)$')     { $o.at_us = $Matches[1] }
    elseif ($w -match '^lvl=(\d+)$')   { $o.lvl = [int]$Matches[1] }
    elseif ($w -match '^mhz=(\d+)$')   { $o.mhz = [int]$Matches[1] }
    elseif ($w -match '^cap=(\d+)$')   { $o.cap = [int]$Matches[1] }
    elseif ($w -match '^bind=(.+)$')   { $o.bind = $Matches[1] }
    elseif ($w -match '^why=(.+)$')    { $o.why = $Matches[1] }
  }
  if ($o.mhz -lt 0) { return $null }
  return $o
}

function Parse-SysctlRow([string]$row) {
  $t = @($row.Trim() -split '\s+' | Where-Object { $_ -ne '' })
  if ($t.Count -lt 5) { return $null }
  if ($t[1] -notmatch '^\d+$' -or $t[2] -notmatch '^\d+$') { return $null }
  $o = [pscustomobject]@{ at_us = $t[0]; lvl = [int]$t[1]; mhz = [int]$t[2]; cap = [int]$t[3]; cap_mhz = ''; bind = ''; why = '' }
  if ($t.Count -ge 6) { $o.why = $t[5] }
  if ($t.Count -ge 7) { $o.bind = $t[6] }
  if ($t.Count -ge 5) { $o.cap_mhz = $t[4] }
  return $o
}

function Summarize($samples) {
  $m = @($samples | ForEach-Object { $_.mhz } | Sort-Object)
  $o = [ordered]@{
    samples = $m.Count
    floor_mhz = $FLOOR_MHZ
    at_floor = @($m | Where-Object { $_ -le $FLOOR_MHZ }).Count
    p50_mhz = $(if ($m.Count) { $m[[int][math]::Floor($m.Count * 0.5)] } else { -1 })
    p95_mhz = $(if ($m.Count) { $m[[math]::Min($m.Count - 1, [int][math]::Floor($m.Count * 0.95))] } else { -1 })
    max_mhz = $(if ($m.Count) { $m[-1] } else { -1 })
    max_lvl = $(if ($samples.Count) { ($samples | Measure-Object -Property lvl -Maximum).Maximum } else { -1 })
    cap_min = $(if ($samples.Count) { ($samples | Where-Object { $_.cap -ge 0 } | Measure-Object -Property cap -Minimum).Minimum } else { -1 })
    by_bind = (($samples | Where-Object { $_.bind } | Group-Object bind | ForEach-Object { $_.Name + '=' + $_.Count }) -join ',')
    by_why  = (($samples | Where-Object { $_.why } | Group-Object why | ForEach-Object { $_.Name + '=' + $_.Count }) -join ',')
  }
  $o.verdict = if (-not $m.Count) { 'no samples' }
    elseif ($o.max_mhz -le $FLOOR_MHZ) {
      if ($o.by_bind -match 'demand|=' ) { 'never-left-the-floor: nothing above the floor was ever voted, so the work is not reaching the GPU' }
      else { 'never-left-the-floor' }
    }
    elseif ($o.p95_mhz -le $FLOOR_MHZ) { 'floor-mostly: only a few samples asked for more' }
    else { 'clocks-rise: the lag is not the GPU sitting at its floor, look at what it is capped by (' + $o.by_bind + ')' }
  return $o
}

if ($SelfTest) {
  $c = Parse-ConsoleLine 'R3b LV at-us=5416652774 lvl=2 mhz=222 cap=13 cause=skinband raw=621 filt=619 skin=432 skin-ok=1 xo=483 acd=1 bind=skinband why=demand tab=1'
  if (-not $c -or $c.mhz -ne 222 -or $c.lvl -ne 2 -or $c.cap -ne 13 -or $c.bind -ne 'skinband' -or $c.why -ne 'demand') { Write-Host 'FAIL console parser' -ForegroundColor Red; exit 1 }
  if (Parse-ConsoleLine 'PianoTouch: raw 1573: min 9946') { Write-Host 'FAIL console parser took a non-LV line' -ForegroundColor Red; exit 1 }
  $s = Parse-SysctlRow '5416652774 2 222 13 1050 0 7 1 1 5 0 0 432 1 621 619 483 0 0'
  if (-not $s -or $s.mhz -ne 222 -or $s.lvl -ne 2 -or $s.cap -ne 13 -or $s.cap_mhz -ne 1050) { Write-Host 'FAIL sysctl parser' -ForegroundColor Red; exit 1 }
  if (Parse-SysctlRow 'PianoA830: R3b THERM at-us=1') { Write-Host 'FAIL sysctl parser took telemetry' -ForegroundColor Red; exit 1 }
  $idle = @(1..10 | ForEach-Object { $c })
  $v = (Summarize $idle).verdict
  if ($v -notmatch 'never-left-the-floor') { Write-Host ('FAIL verdict on an idle history: ' + $v) -ForegroundColor Red; exit 1 }
  $up = @($c) + @(1..9 | ForEach-Object { [pscustomobject]@{ at_us='1'; lvl=9; mhz=967; cap=13; cap_mhz='1050'; bind='skinband'; why='demand' } })
  if ((Summarize $up).verdict -notmatch 'clocks-rise') { Write-Host 'FAIL verdict on a loaded history' -ForegroundColor Red; exit 1 }
  Write-Host 'PASS: 0 failure(s)'
  exit 0
}

$samples = @()
if ($FromFile -ne '') {
  if (-not (Test-Path -LiteralPath $FromFile)) { Write-Host ('no such capture: ' + $FromFile) -ForegroundColor Red; exit 1 }
  # A resident capture is hundreds of megabytes, so read it lazily and keep only the newest samples: the question is what the
  # governor did at the end of the window, and a 167 MB Get-Content would have spent more time and memory than the answer.
  $keep = if ($Seconds -gt 0) { [int]($Seconds * 20) } else { 200000 }
  $q = New-Object 'System.Collections.Generic.Queue[object]'
  $fs = [IO.File]::Open((Resolve-Path -LiteralPath $FromFile).Path, [IO.FileMode]::Open, [IO.FileAccess]::Read, [IO.FileShare]::ReadWrite)  # the resident capture holds the file
  try {
    $sr = New-Object IO.StreamReader($fs)
    while (-not $sr.EndOfStream) {
      $p = Parse-ConsoleLine $sr.ReadLine()
      if ($p) { $q.Enqueue($p); if ($q.Count -gt $keep) { $q.Dequeue() | Out-Null } }
    }
    $sr.Dispose()
  } finally { $fs.Dispose() }
  $samples = @($q)
  Write-Host ('console LV samples from ' + (Split-Path -Leaf $FromFile) + ': ' + $samples.Count)
} else {
  if ($Run -ne '') { Write-Host ('load command on the board: ' + $Run); & ssh -n -p $SshPort -i $KEY -o StrictHostKeyChecking=no "-oUserKnownHostsFile=$UKH" -o BatchMode=yes -o LogLevel=ERROR -o ConnectTimeout=8 "root@$Board" $Run 2>&1 | Out-Null }
  $end = (Get-Date).AddSeconds($Seconds)
  while ((Get-Date) -lt $end) {
    $row = (& ssh -n -p $SshPort -i $KEY -o StrictHostKeyChecking=no "-oUserKnownHostsFile=$UKH" -o BatchMode=yes -o LogLevel=ERROR -o ConnectTimeout=6 "root@$Board" 'sysctl -n machdep.piano_gpu_state' 2>&1) -join ' '
    $p = Parse-SysctlRow $row
    if ($p) { $samples += $p } else { Write-Host ('unreadable sysctl row: ' + ($row -replace '\s+',' ').Substring(0, [Math]::Min(90, $row.Length))) }
    Start-Sleep -Milliseconds $IntervalMs
  }
  Write-Host ('sysctl samples: ' + $samples.Count)
}
if (-not $samples.Count) { Write-Host 'no GPU state could be read'; exit 2 }
$sum = Summarize $samples
foreach ($k in $sum.Keys) { Write-Host ($k + ' = ' + $sum[$k]) }
if ($OutJson -ne '') {
  ($sum | ConvertTo-Json -Compress) | Set-Content -LiteralPath $OutJson -Encoding ascii
  Write-Host ('wrote ' + $OutJson)
}
