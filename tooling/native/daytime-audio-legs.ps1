# The audio legs cannot run at 03:00: the owner's 09:00-22:00 window holds anything that makes sound, so a set written in the
# night comes back from the acceptance pass with every audio row missing - including the one the owner reported (the sound that
# has to survive a few real fullscreen transitions) and the flip arm that grades the controls. This is the second shift: it waits
# for the install record, waits for the diagnostic chains to hand the tablet back, waits for the window, then runs the legs that
# make sound on the set the record was graded on and rebuilds that record so the table says so.
#
#   tooling/native/daytime-audio-legs.ps1 -Prefix ul105wdt
#   tooling/native/daytime-audio-legs.ps1 -Prefix ul105wdt -NoRun     # prove the waits, run nothing
#
# Two rules hold it in line. It never starts a leg while another round owns the tablet (the same process list
# tooling/native/chain-damage-ab.ps1 honours), because two rounds sharing one ssh channel produce a table nobody can read. And it
# writes nothing to the tablet's storage: the board is expected to be back on the set the chains left, so a unit still sitting on
# the injection set would grade touch rows that daily-checks rightly refuses - which is why the chains' own end is a wait here.
param([Parameter(Mandatory=$true)][string]$Prefix,
      [string]$Record = '', [string]$Board = '192.168.31.98', [int]$SshPort = 2222,
      [string]$Key = 'retained\backups\usb-dev-key\dev2', [int]$MaxHours = 60,[switch]$NoRun,[switch]$Anytime)
. (Join-Path $PSScriptRoot 'board-up.ps1')
$ErrorActionPreference = 'Continue'
Set-Location (Join-Path $PSScriptRoot '..\..')
$started = Get-Date
$PS = 'C:\WINDOWS\System32\WindowsPowerShell\v1.0\powershell.exe'
$UKH = '-oUserKnownHostsFile=' + (Join-Path $env:TEMP 'piano-known-hosts')
$SSH = @('-n', '-p', "$SshPort", '-i', $Key, '-o', 'StrictHostKeyChecking=no', $UKH, '-o', 'BatchMode=yes', '-o', 'LogLevel=ERROR', '-o', 'ConnectTimeout=8')
if (-not $Record) { $Record = 'logs\' + $Prefix + '-acceptance.md' }
$log = 'logs\' + $Prefix + '-audiolegs.log'
function L([string]$m) { $line = (Get-Date -Format 'MM-dd HH:mm:ss') + ' | ' + $m; Add-Content -Path $log -Value $line; $line }
function Up { (((ssh @SSH ('root@' + $Board) $script:UpMarkerAsk 2>&1) | Out-String) -match $script:UpPattern) }
function Busy {
  @(Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" -EA SilentlyContinue |
    Where-Object { $_.CommandLine -match 'chain-ul106\.ps1|chain-damage-ab\.ps1|resume-and-accept\.ps1|watch-and-resume\.ps1|element-fullscreen-round\.ps1|fullscreen-leg\.ps1|daily-checks\.ps1|esp-write-round\.ps1|control-on-panel-check\.ps1|pulse-controls-check\.ps1|cold-boot-round\.ps1|hard-reset-round\.ps1|device-switch-round\.ps1|normal-restart-round\.ps1|overnight-suite\.ps1' })
}
$deadline = $started.AddHours($MaxHours)
L ('=== audio shift for ' + $Prefix + ': waiting for ' + $Record + ', then the chains, then the owner audio window')
while (-not (Test-Path $Record)) {
  if ($Anytime) { L ($Record + ' is not on disk; -Anytime says the owner asked for these legs now, so the wait is skipped'); break }
  if ((Get-Date) -gt $deadline) { L ('give up: ' + $Record + ' never appeared within ' + $MaxHours + ' h'); exit 4 }
  Start-Sleep -Seconds 180
}
L ('install record on disk from ' + (Get-Item $Record).LastWriteTime.ToString('MM-dd HH:mm') + ' (' + (Get-Item $Record).Length + ' B)')
while ($true) {
  $b = @(Busy)
  if ($b.Count -eq 0) { break }
  if ((Get-Date) -gt $deadline) { L ('give up: ' + $b.Count + ' round(s) still own the tablet after ' + $MaxHours + ' h'); exit 5 }
  $who = @($b | ForEach-Object { (($_.CommandLine -replace '.*native[\\/]', '' ) -replace '\.ps1.*', '' + '') }) -join ','
  L ('the tablet belongs to ' + $who + ' (pid ' + (($b | ForEach-Object { $_.ProcessId }) -join ',') + '): standing aside'); Start-Sleep -Seconds 300
}
# The window is the owner's, so the owner lifting it is the only thing that can release these legs early: -Anytime says
# "the owner is at the machine and the quiet hours are lifted for this shift", and it says so in the log so a table read
# the next morning knows the sound was made out of hours on purpose.
if ($Anytime) { L 'the owner lifted the quiet window for this shift: these legs make sound at this hour on purpose' }
else {
while ($true) {
  $h = (Get-Date).Hour
  if ($h -ge 9 -and $h -lt 22) { break }
  if ((Get-Date) -gt $deadline) { L 'give up waiting for the owner audio window (09:00-22:00)'; exit 6 }
  L ('quiet hours: hour ' + $h + ', these legs make sound'); Start-Sleep -Seconds 600
}
}
if (-not (Up)) { L 'the board does not answer on ssh: an audio row taken on a blind channel is worse than a missing one, stopping'; exit 7 }
if ($NoRun) { L '-NoRun: every wait is satisfied and nothing was run'; exit 0 }
$tag = $Prefix + '-audio'
$argv_ = @('-Tag', $tag, '-Board', $Board, '-SshPort', "$SshPort", '-Audio', '-Pulse', '-Fullscreen', '-Ramp', '-Controls', '-FlipAB', '-FlipRate', '-GlassAB', '-Backdrop', '-Mse', '-FenceAB')
L ('running: daily-checks ' + ($argv_ -join ' '))
& $PS -NoProfile -ExecutionPolicy Bypass -File tooling\native\daily-checks.ps1 @argv_ 2>&1 |
  ForEach-Object { Add-Content -Path $log -Value ('    ' + ($_ -replace '\s+', ' ')) }
L ('daily-checks exit=' + $LASTEXITCODE + ' -> logs\' + $tag + '-daily.log')
& $PS -NoProfile -ExecutionPolicy Bypass -File tooling\native\acceptance-summary.ps1 -Prefix $Prefix 2>&1 |
  ForEach-Object { Add-Content -Path $log -Value ('    ' + ($_ -replace '\s+', ' ')) }
L ('acceptance-summary exit=' + $LASTEXITCODE + ' -> ' + $Record)
L 'audio shift done'

