# The chain that runs after ul105's acceptance pass, with nobody in front of the tablet.
#
#   tooling/native/chain-ul106.ps1                      # waits, then writes the injection set and runs the round it unlocks
#   tooling/native/chain-ul106.ps1 -Url <page> [-NoWrite] [-MaxHours 26]
#
# Why it exists: the two things the owner reported on 2026-12-04 (the fullscreen animation is choppy and after a few
# transitions the sound is gone, plus controls that stay invisible until hovered) live on a page's own element fullscreen,
# and this WebKit cannot be taken there from a scripted client at all
# (docs/results-2026-12-04-a-wkwebview-hands-out-no-requestfullscreen-for-a-div-so-element-fullscreen-needs-the-glass.md).
# The only unattended way is the panel's own frame injection, which exists only on a boot carrying piano-touch-inject=1.
# The order matters: the acceptance pass runs on the locked set (ul105, k27 0082) so its touch verdicts mean something, and
# only afterwards does the diagnostic set go on, because daily-checks voids a touch axis verdict while injection is live.
# The injection set moved to ul114-touchinject: ul106 is built on the ul105 payload, and check-image-carriers.py reads it as
# MISSING both audio-guard needles, so a fullscreen round run on it would grade a PianoAudio that cannot name which side a
# silence sits on - the same mistake that made a mute look like a relapse. ul114 is ul113's payload plus piano-touch-inject=1
# (two files differ from ul113: kernel.macho.adt and unixnu.toml; the macOS line is byte for byte the same, and the guard and
# the damage arm come along). The set written back afterwards is ul113 for the same reason: it is the set the record is graded on.
param([string]$WaitTag = 'ul113acc', [string]$Esp = 'out/persistent/ul114-touchinject.img',
      [string]$Expect = '7cc00e8af2e1d9e3ea8c5ed1af2630b55810eac0793bcf5018d9d9aac406a839',
      [string]$Url = 'https://www.bilibili.com', [int]$MaxHours = 62, [switch]$NoWrite)
$ErrorActionPreference = 'Continue'
Set-Location (Join-Path $PSScriptRoot '..\..')
$started = Get-Date
$log = 'logs\ul106-chain.log'
function L([string]$m) { $line = (Get-Date -Format 'MM-dd HH:mm:ss') + ' | ' + $m; Add-Content -Path $log -Value $line; $line }
$PS = 'C:\WINDOWS\System32\WindowsPowerShell\v1.0\powershell.exe'
$record = 'logs\' + $WaitTag + '-acceptance.md'
L ('=== chain: waiting for ' + $record + ' (the acceptance pass on the locked set), then ' + $Esp)
$deadline = $started.AddHours($MaxHours)
while (-not (Test-Path $record)) {
  if ((Get-Date) -gt $deadline) { L ('give up: ' + $record + ' never appeared within ' + $MaxHours + ' h'); exit 4 }
  Start-Sleep -Seconds 180
}
if ((Get-Item $record).LastWriteTime -lt $started.AddMinutes(-5)) {
  L ($record + ' predates this chain (written ' + (Get-Item $record).LastWriteTime + '): the pass it describes is not this one, so waiting for a newer one')
  $mark = (Get-Item $record).LastWriteTime
  while ((Get-Item $record).LastWriteTime -le $mark) {
    if ((Get-Date) -gt $deadline) { L 'give up: the acceptance record never refreshed'; exit 4 }
    Start-Sleep -Seconds 180
  }
}
L ('acceptance record is in: ' + (((Get-Content $record | Select-String -Pattern '^ACCEPTANCE: |^OPEN: ' | Select-Object -First 6) -join ' ;; ') -replace '\s+', ' '))
# Which way the glass maps, read off the driver's own line, because the press point has to agree with it.
# The press point is in panel pixels and this unit's glass is mounted with Y reversed, so guessing wrong presses the mirrored
# row. The grep below looks for what PianoTouch prints ("orientation: flip X 0, Y 1"); when no capture covers the
# boot, the build-time truth is used instead of a coin flip: PIANO_TOUCH_INVERT_Y=1, and flip Y 1 in every log.
# Injection is not a finger on the sensor: machdep.piano_touch_inject takes contacts in panel pixels and plays them as decoded
# panel frames (package/PianoTouch/TouchInject.h:9-11, PianoTouch::playInject), which is the same space the pointer ends
# up in. The boot's flipY corrects sensor rows into panel rows, so mirroring a scripted contact a second time would press the
# mirrored row. The orientation line below is read as evidence and printed, never used to mirror.
$flip = $false; $flipLine = ''
$cons = Get-ChildItem logs\usb-console -Filter '*.log' -Recurse -EA SilentlyContinue | Sort-Object LastWriteTime -Descending | Select-Object -First 3
foreach ($c in $cons) {
  $m = (Select-String -Path $c.FullName -Pattern 'orientation: flip X (0|1), Y (0|1)' | Select-Object -Last 1)
  if ($m) { $flipLine = ($m.Line -replace '\s+', ' '); $flip = ($m.Matches[0].Groups[2].Value -eq '1'); break }
}
L ('orientation on the glass: ' + $(if ($flipLine) { $flipLine } else { 'no orientation line in the captured console' }) + '; scripted contacts are panel pixels, so the round presses without mirroring either way')
if (-not $NoWrite) {
  L ('writing the injection set: ' + $Esp)
  & $PS -NoProfile -ExecutionPolicy Bypass -File tooling\native\esp-write-round.ps1 -ESP $Esp -Expect $Expect -Tag ul106inj -FromAbl 2>&1 |
    ForEach-Object { Add-Content -Path $log -Value ('    ' + ($_ -replace '\s+', ' ')) }
  $rc = $LASTEXITCODE
  L ('esp-write-round exit=' + $rc)
  if ($rc -ne 0) { L 'the write did not prove itself: stopping, because the round would run on a set nobody installed'; exit 8 }
  Start-Sleep -Seconds 150
}
# The page makes sound, so the owner's 09:00-22:00 window binds this round exactly as it binds the audio legs.
while ($true) {
  $h = (Get-Date).Hour
  if ($h -ge 9 -and $h -lt 22) { break }
  if ((Get-Date) -gt $deadline) { L 'give up waiting for the audio window'; exit 4 }
  L ('quiet hours: hour ' + $h + ', the element round makes sound through the page'); Start-Sleep -Seconds 600
}
# The console is the only witness for three things this pass is graded on: the four hops inside a slow fullscreen animation,
# the line a latched audio mute prints (sleep-contract1: owner fail-safe mute) and PianoTouch's own orientation line. A
# per-round capture cannot see a spontaneous reboot, so one resident capture covers the whole pass; it hands the ports to any
# round that touches logs\usb-console\.busy, so it never fights a leg (tooling/native/capture-com.ps1 -Resident).
foreach ($old in @(& Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" -EA SilentlyContinue | Where-Object { $_.CommandLine -match 'capture-com\.ps1' -and $_.CommandLine -match '-Resident' })) { Stop-Process -Id $old.ProcessId -Force -EA SilentlyContinue }
$null = Start-Process $PS -ArgumentList @('-NoProfile','-ExecutionPolicy','Bypass','-File','tooling\native\capture-com.ps1','-Resident') -WindowStyle Hidden
Start-Sleep -Seconds 6
$comPid = @(& Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" -EA SilentlyContinue | Where-Object { $_.CommandLine -match 'capture-com\.ps1' -and $_.CommandLine -match '-Resident' } | ForEach-Object { $_.ProcessId })
L ('resident console capture ' + $(if ($comPid) { 'PID ' + ($comPid -join ',') } else { 'did not start' }) + ' (segments in logs\usb-console\resident\)')
$a = @('-Tag', 'ul106efs', '-Url', $Url, '-Toggles', 6, '-PeriodMs', 6000)
# (no -FlipY: see the note above - panel-pixel contacts already arrive where the pointer goes)
L ('running: element-fullscreen-round ' + ($a -join ' '))
& $PS -NoProfile -ExecutionPolicy Bypass -File tooling\native\element-fullscreen-round.ps1 @a 2>&1 |
  ForEach-Object { Add-Content -Path $log -Value ('    ' + ($_ -replace '\s+', ' ')) }
L ('element round exit=' + $LASTEXITCODE + ' -> logs\ul106efs-efsround.log')
foreach ($p in @(& Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" -EA SilentlyContinue | Where-Object { $_.CommandLine -match 'capture-com\.ps1' -and $_.CommandLine -match '-Resident' })) { Stop-Process -Id $p.ProcessId -Force -EA SilentlyContinue }
L 'resident console capture stopped: the ports are free for the next round'
L 'note: the touch axis legs are void on this set by design (daily-checks refuses a verdict while injection is live), so no acceptance record is built for the ul106inj prefix'
if (-not $NoWrite) {
  # The machine has to end on the daily set: the injection argument is TEST-ONLY and it voids a touch verdict, so a unit left
  # on ul106 is a unit nobody can certify. Back to the set the acceptance record was taken on, same proof as the first write.
  L ('writing the locked set back: ul113-budget.img (the set ' + $record + ' was graded on)')
  & $PS -NoProfile -ExecutionPolicy Bypass -File tooling\native\esp-write-round.ps1 -ESP out/persistent/ul113-budget.img -Expect 9f0af4137cecd1c25956804a42829524fb5340caa82db09bbdbaeaac757b3a1a -Tag ul113back -FromAbl 2>&1 |
    ForEach-Object { Add-Content -Path $log -Value ('    ' + ($_ -replace '\s+', ' ')) }
  L ('write back exit=' + $LASTEXITCODE)
}
L 'chain done'
