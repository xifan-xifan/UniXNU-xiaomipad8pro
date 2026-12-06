# The console of a boot that died too hard to print anything is not lost: k27 0055 (pstore-console=0x9cb00000,
# pstore-console-size=0x700000, both in the installed line) mirrors every console byte into a no-map RAM region that
# survives a reset, and tooling/native/xnu-log.py decodes its majority-voted ring. The only door that can read it after
# a hard hang is ABL fastboot, and a parked board has to be forced into fastboot by hand - so the one physical action a
# park already costs should also buy the evidence, before anything is flashed over it.
#   tooling/native/pstore-capture.ps1 [-Unit 7ccdd855] [-Addr 9cb00000] [-Size 700000] [-Tag park1] [-SelfTest]
# Stop tooling/native/flash-on-arrival.ps1 first: it flashes the moment the unit appears, and the ESP write is not what
# is being asked for here.
param([string]$Unit = '7ccdd855', [string]$Addr = '9cb00000', [string]$Size = '700000', [string]$Tag = 'park',
      [int]$WaitSeconds = 90, [switch]$SelfTest)
$ErrorActionPreference = 'Continue'
$D = Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
Set-Location $D
$F = Join-Path $D 'out\pt33\platform-tools\fastboot.exe'
$PY = 'D:\python3\python.exe'
$bin = 'logs\pstore-' + $Tag + '.bin'
$log = 'logs\pstore-' + $Tag + '.log'
function L([string]$m) { $line = (Get-Date -Format 'MM-dd HH:mm:ss') + ' | ' + $m; Add-Content -Path ('logs\pstore-' + $Tag + '-steps.log') -Value $line; $line }
if ($SelfTest) {
  # What the step list has to look like if a park is ever going to be read: the dump goes to a file that xnu-log.py
  # decode accepts (its third argument), and nothing here writes to the board beyond a read.
  $cmd = 'oem dump ' + $Addr + ' ' + $Size
  $ok = @()
  $ok += @{ n = 'the address and size are the installed boot arguments'; v = ($Addr -eq '9cb00000' -and $Size -eq '700000') }
  $ok += @{ n = 'the reader takes a dump file'; v = ((Get-Content tooling\native\xnu-log.py -TotalCount 6) -join ' ' -match 'decode DUMP.bin') }
  $ok += @{ n = 'the ask is a read'; v = (-not ($cmd -match 'erase|flash|wipe')) }
  $bad = @($ok | Where-Object { -not $_.v })
  foreach ($o in $ok) { L ($($(if ($o.v) { 'ok  ' } else { 'FAIL' }) ) + ' ' + $o.n) }
  if ($bad) { Write-Output ('FAILURES: ' + $bad.Count); exit 1 }
  Write-Output 'pstore capture: all checks passed'; exit 0
}
New-Item -ItemType Directory -Path 'logs' -Force | Out-Null
$deadline = (Get-Date).AddSeconds($WaitSeconds)
$on = $false
while ((Get-Date) -lt $deadline) {
  $w = ((& $F devices 2>&1) | Out-String)
  if ($w -match ('(?m)^\s*' + [regex]::Escape($Unit) + '\s+fastboot')) { $on = $true; break }
  Start-Sleep -Milliseconds 500
}
if (-not $on) { L ($Unit + ' was not in fastboot within ' + $WaitSeconds + ' s, so nothing was read'); Write-Output 'no board'; exit 2 }
L ('the unit is in fastboot; dumping ' + $Size + ' bytes at ' + $Addr)
& $F -s $Unit oem dump $Addr $Size 2>&1 | Out-File -Encoding UTF8 ($bin + '.ask')
# fastboot writes the dump to stdout only for some builds, so both spellings land in the same place: a file named by the
# command, or the bytes it echoed. Whichever yields a signature xnu-log.py recognises is the one that worked.
$cands = @($bin + '.ask', $bin)
foreach ($c in $cands) {
  if (-not (Test-Path $c)) { continue }
  $head = [IO.File]::ReadAllBytes($c)
  if ($head.Length -lt 12) { continue }
  $sig = [Text.Encoding]::ASCII.GetString($head[0..3])
  if ($sig -match '^DBG') { Copy-Item $c $bin -Force; L ($c + ' holds a ' + $sig + ' mailbox (' + $head.Length + ' B)'); break }
}
if (-not (Test-Path $bin)) { L 'no DBG* mailbox came back: this ABL does not answer oem dump, and the ring stays unread'; Write-Output 'no mailbox'; exit 3 }
& $PY tooling\native\xnu-log.py decode $bin > $log 2>&1
L ('decoded to ' + $log + ' (' + (Get-Item $log).Length + ' B); the last lines:'); (Get-Content $log -Tail 6) | ForEach-Object { L ('  ' + $_) }
exit 0
