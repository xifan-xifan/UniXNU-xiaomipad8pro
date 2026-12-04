# The damage arm: is the panel losing what a page drew because only a dirty region is recomposed?
#
#   tooling/native/chain-damage-ab.ps1                # waits for the injection round, then runs the legs with damage off
#   tooling/native/chain-damage-ab.ps1 -NoWrite
#
# Why this arm exists: the owner's white controls are invisible until the pointer moves onto them, and the page asks for plain
# 0.8 white with no backdrop-filter, so the exponent arm (pulse-controls-check -Ramp) and the covering-layer arm (the element
# round's chrome-band diff) are the two suspects already wired. Neither one can see a region that is never recomposed at all,
# and damage copies (native-gop-display-damage, on by default since 2026-11-12, NativeGopDisplay.cpp:960) is exactly that rule.
# ul109-damage0 is ul106's set plus native-gop-display-damage=0, so the single variable between the arms is recomposition.
#
# The ul49 lesson, honoured in code: an arm whose variable never landed scores nothing. The driver says which rule it is
# running ("damage copies off (native-gop-display-damage=0)", NativeGopDisplay.cpp:1063), so that line is demanded before any
# leg is timed, and a boot without it writes the daily set back instead of producing a number.
param([string]$Esp = 'out/persistent/ul109-damage0.img',
      [string]$Expect = '9b22e90cd6352ebf7b898cec429a32327f4b3b5f1d12b874c2d54f5577b4454c',
      [string]$Url = 'https://www.bilibili.com',
      [string]$Board = '192.168.31.98', [int]$SshPort = 2222,
      [string]$Key = 'retained\backups\usb-dev-key\dev2',
      [string]$WaitLog = 'logs\ul106-chain.log',
      [string]$BackEsp = 'out/persistent/ul105-restartwdt.img',
      [string]$BackExpect = '1536c2cce9ba4d98d2fceb4bf7504fc5d85e5cea05d19a09bcd84362418a079f',
      [int]$MaxHours = 34, [switch]$NoWrite)
. (Join-Path $PSScriptRoot 'board-up.ps1')
$ErrorActionPreference = 'Continue'
Set-Location (Join-Path $PSScriptRoot '..\..')
$started = Get-Date
$PS = 'C:\WINDOWS\System32\WindowsPowerShell\v1.0\powershell.exe'
# Each ssh option is spelled out rather than splatted from an array: with a redirected stdin the joined
# `-oUserKnownHostsFile=<path>` element reaches ssh as `-o UserKnownHostsFile` with no value, and every read through it then
# dies with "no argument after keyword" while looking like a board that says nothing.
$KH = Join-Path $env:TEMP 'piano-known-hosts'
$SSH = @('-n', '-p', "$SshPort", '-i', $Key, '-o', 'StrictHostKeyChecking=no', ('-oUserKnownHostsFile=' + $KH), '-o', 'BatchMode=yes', '-o', 'LogLevel=ERROR', '-o', 'ConnectTimeout=8')
$log = 'logs\ul109-chain.log'
function L([string]$m) { $line = (Get-Date -Format 'MM-dd HH:mm:ss') + ' | ' + $m; Add-Content -Path $log -Value $line; $line }
function Board([string]$c) { (((ssh @SSH ('root@' + $Board) $c 2>&1) | Out-String) -replace "`r", '') }
function Up { ((Board $script:UpMarkerAsk) -match $script:UpPattern) }

# The predicate carries double quotes; as one ssh argument they arrive doubled-escaped and the predicate then matches nothing,
# which this leg would read as "the arm did not land". A quoted script goes through stdin, with -n off so the pipe stays open.
$SSHin = @($SSH | Where-Object { $_ -ne '-n' })
function BoardIn([string]$script) { (((((($script -replace "`r", '')) | ssh -p $SshPort -i $Key -o StrictHostKeyChecking=no -o UserKnownHostsFile=$KH -o BatchMode=yes -o LogLevel=ERROR -o ConnectTimeout=8 ('root@' + $Board) 'sh -s' 2>&1)) | Out-String) -replace "`r", '') }

if (-not (Test-Path $Esp)) { L ('the arm image is not here: ' + $Esp); exit 2 }
# The digest is read through .NET on purpose: a powershell.exe started as a child of this one answers Get-FileHash with
# 'not recognized as a cmdlet', and an empty digest must never be what stops (or lets) a write.
$have = ''
$have = ''; try { $fs = [IO.File]::OpenRead((Resolve-Path $Esp)); try { $have = (([Security.Cryptography.SHA256]::Create().ComputeHash($fs) | ForEach-Object { $_.ToString('x2') }) -join '') } finally { $fs.Dispose() } } catch { L ('the hash could not be read: ' + $_.Exception.Message + ' (cwd ' + (Get-Location) + ')') }
if ($have -ne $Expect) { L ('refusing to flash ' + $Esp + ': ' + $have + ' is not the recorded ' + $Expect); exit 2 }
L ('=== damage arm: ' + $Esp + ' ' + $have.Substring(0, 8) + ', waiting for ' + $WaitLog + ' to finish its own round first')
$deadline = $started.AddHours($MaxHours)

# Arm A is the injection round that is already scheduled. Waiting for its end line keeps the two arms from ever holding the
# tablet at the same time, which is the one way this kind of chain corrupts its own evidence.
$mark = if (Test-Path $WaitLog) { (Get-Item $WaitLog).LastWriteTime } else { $started }
while ($true) {
  $done = @(); if ((Test-Path $WaitLog) -and (Get-Item $WaitLog).LastWriteTime -gt $started) { $done = @(Select-String -Path $WaitLog -Pattern 'chain done') }
  if ($done.Count -gt 0) { break }
  if (-not $NoWrite -and (Test-Path 'logs\ul106efs-efsround.log') -and ((Get-Item 'logs\ul106efs-efsround.log').LastWriteTime -gt $started)) {
    $quiet = @(Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" -EA SilentlyContinue | Where-Object { $_.CommandLine -match 'chain-ul106\.ps1|capture-com\.ps1|resume-and-accept\.ps1|watch-and-resume\.ps1|element-fullscreen-round\.ps1|fullscreen-leg\.ps1|daily-checks\.ps1|esp-write-round\.ps1' })
    if ($quiet.Count -eq 0) { L 'the injection chain is no longer running and its round is on disk: taking the tablet'; break }
  }
  if ((Get-Date) -gt $deadline) { L ('give up: ' + $WaitLog + ' never reported its own end within ' + $MaxHours + ' h'); exit 4 }
  Start-Sleep -Seconds 180
}
L ('arm A is on disk: ' + (((Get-Content 'logs\ul106efs-efsround.log' -EA SilentlyContinue | Select-String -Pattern 'the driver at the stop:|bars: |sound' | Select-Object -Last 3) -join ' ;; ') -replace '\s+', ' '))

while ($true) {
  $h = (Get-Date).Hour
  if ($h -ge 9 -and $h -lt 22) { break }
  if ((Get-Date) -gt $deadline) { L 'give up waiting for the audio window'; exit 4 }
  L ('quiet hours: hour ' + $h + ', these legs make sound through the page'); Start-Sleep -Seconds 600
}

if (-not $NoWrite) {
  L ('writing the arm: ' + $Esp)
  & $PS -NoProfile -ExecutionPolicy Bypass -File tooling\native\esp-write-round.ps1 -ESP $Esp -Expect $Expect -Tag ul109dmg -FromAbl 2>&1 |
    ForEach-Object { Add-Content -Path $log -Value ('    ' + ($_ -replace '\s+', ' ')) }
  if ($LASTEXITCODE -ne 0) { L ('the write did not prove itself (exit ' + $LASTEXITCODE + '): stopping'); exit 8 }
  $until = (Get-Date).AddMinutes(25)
  while ((Get-Date) -lt $until -and -not (Up)) { Start-Sleep -Seconds 30 }
  if (-not (Up)) { L 'the arm booted but nobody answers on the channel: leaving the set as it is for the watchers'; exit 6 }
}

$Landed = (BoardIn ('log show --style compact --last boot --predicate ''eventMessage CONTAINS "damage copies off"'' 2>&1 | grep -a -m2 "damage copies off"'))
if ($Landed -notmatch 'damage copies off') {
  L ('the argument did not reach the driver; this boot measures nothing. composition line: ' + (((BoardIn ('log show --style compact --last boot --predicate ''eventMessage CONTAINS "composition: layer 0 the frame"'' 2>&1 | tail -2')) -replace '\s+', ' ')))
  if (-not $NoWrite) {
    & $PS -NoProfile -ExecutionPolicy Bypass -File tooling\native\esp-write-round.ps1 -ESP $BackEsp -Expect $BackExpect -Tag ul105back -FromAbl 2>&1 |
      ForEach-Object { Add-Content -Path $log -Value ('    ' + ($_ -replace '\s+', ' ')) }
  }
  exit 9
}
L ('the driver is running without damage copies: ' + (($Landed -replace '\s+', ' ')))

$null = Start-Process $PS -ArgumentList @('-NoProfile','-ExecutionPolicy','Bypass','-File','tooling\native\capture-com.ps1','-Resident') -WindowStyle Hidden
Start-Sleep -Seconds 6
L 'resident console capture started for the arm'
$a = @('-Tag', 'ul109dmg', '-Url', $Url, '-Toggles', 6, '-PeriodMs', 6000)
L ('running the same round arm A ran: element-fullscreen-round ' + ($a -join ' '))
& $PS -NoProfile -ExecutionPolicy Bypass -File tooling\native\element-fullscreen-round.ps1 @a 2>&1 |
  ForEach-Object { Add-Content -Path $log -Value ('    ' + ($_ -replace '\s+', ' ')) }
L ('element round (damage off) exit=' + $LASTEXITCODE + ' -> logs\ul109dmg-efsround.log')
& $PS -NoProfile -ExecutionPolicy Bypass -File tooling\native\pulse-controls-check.ps1 -Tag ul109dmg -Board $Board -SshPort $SshPort -Ramp -Fullscreen 2>&1 |
  ForEach-Object { Add-Content -Path $log -Value ('    ' + ($_ -replace '\s+', ' ')) }
L ('pulse controls (damage off) exit=' + $LASTEXITCODE)
& $PS -NoProfile -ExecutionPolicy Bypass -File tooling\native\fullscreen-leg.ps1 -Tag ul109dmg -Board $Board -SshPort $SshPort -PageUrl $Url -Toggles 6 -PeriodMs 6000 2>&1 |
  ForEach-Object { Add-Content -Path $log -Value ('    ' + ($_ -replace '\s+', ' ')) }
L ('fullscreen leg (damage off) exit=' + $LASTEXITCODE)
foreach ($p in @(& Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" -EA SilentlyContinue | Where-Object { $_.CommandLine -match 'capture-com\.ps1' -and $_.CommandLine -match '-Resident' })) { Stop-Process -Id $p.ProcessId -Force -EA SilentlyContinue }

foreach ($arm in @('ul106efs', 'ul109dmg')) {
  $src = @(Get-ChildItem ('logs\' + $arm) -Filter '*.log' -EA SilentlyContinue) + @(Get-ChildItem 'logs' -Filter ($arm + '*.log') -EA SilentlyContinue)
  $lines = @($src | ForEach-Object { Select-String -Path $_.FullName -Pattern 'bars: |ramp|exponent|sound|band|glyph|audio|the driver at the stop:|verdict|FAIL|PASS' } | Select-Object -Last 4 | ForEach-Object { ($_.Line -replace '\s+', ' ') })
  Add-Content -Path 'logs\damage-ab.md' -Value ('- ' + $arm + ': ' + ($lines -join ' ;; '))
}
L 'comparison lines written to logs\damage-ab.md'

if (-not $NoWrite) {
  L ('writing the daily set back: ' + $BackEsp)
  & $PS -NoProfile -ExecutionPolicy Bypass -File tooling\native\esp-write-round.ps1 -ESP $BackEsp -Expect $BackExpect -Tag ul105back -FromAbl 2>&1 |
    ForEach-Object { Add-Content -Path $log -Value ('    ' + ($_ -replace '\s+', ' ')) }
  L ('write back exit=' + $LASTEXITCODE)
}
L 'damage arm done'
