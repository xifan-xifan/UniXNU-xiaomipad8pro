# Watch for touch without asking anyone to touch on a beat.
#
# Two things have to be true for a finger to look like a pointer, and they fail separately: the controller has to announce its
# frames (docs/drivers/touch.md row "Frames at rest": ~0.5/s with nobody on the glass, 79 reads/s under a finger), and macOS has to
# move the cursor window in response. A guided probe needs a finger on a schedule; this one needs nobody, so it can run for an hour
# beside the bench and grade whatever the owner does anyway. One line per round in logs\touch-<Tag>-passive.jsonl, a verdict in
# logs\touch-<Tag>-passive.json:
#
#   tooling/native/touch-passive-watch.ps1 -Tag ul50fw -Rounds 40      # 40 rounds of 30 s
#
# -AutoRelease posts the missing button-up when a round finds the left button held in every sample and nothing on the glass, which is
# the stuck drag of docs/results-2026-12-01-the-display-off-mute-put-the-pointer-in-a-drag-that-never-ended.md.
param([string]$Board = '192.168.31.98', [string]$Tag = 'passive', [string]$Key = 'retained\backups\usb-dev-key\dev2',
      [int]$Rounds = 20, [int]$Round = 30, [switch]$AutoRelease)
$ErrorActionPreference = 'Continue'
Set-Location (Join-Path $PSScriptRoot '..\..')
function Str($b) { ($b | ForEach-Object { "$_" }) -join ' ' }
function Board($c) { Str (& ssh -n -p 2222 -i $Key -o StrictHostKeyChecking=no -o UserKnownHostsFile=$env:TEMP\piano-known-hosts -o BatchMode=yes -o LogLevel=ERROR -o ConnectTimeout=10 -o ServerAliveInterval=5 -o ServerAliveCountMax=3 "root@$Board" $c 2>&1) }
function Frames { $m = [regex]::Match((Board 'ioreg -l -w 0 -c PianoTouch | grep piano-touch-frames'), '(\d+)'); if ($m.Success) { [long]$m.Groups[1].Value } else { -1 } }
if ((Board 'test -x /Users/Shared/piano-pointer && echo yes') -notmatch 'yes') { Write-Output 'piano-pointer is not on the board (/Users/Shared): daily-checks stages it'; exit 3 }
$jsonl = 'logs\touch-' + $Tag + '-passive.jsonl'
if (-not (Test-Path logs)) { New-Item -ItemType Directory -Path logs | Out-Null }
$maxRate = 0.0; $moved = 0; $releases = 0
for ($r = 1; $r -le $Rounds; $r++) {
  $f0 = Frames
  $w = Board "/Users/Shared/piano-pointer watch $Round"
  $f1 = Frames
  $mm = [regex]::Match($w, 'watched (\d+) samples in (\d+) s: (\d+) position changes, left held in (\d+) of them, (\d+) failed reads')
  if (-not $mm.Success) { Write-Output ('round ' + $r + ': the watcher said nothing: ' + $w.Substring(0, [Math]::Min(120, $w.Length))); continue }
  $samples = [int]$mm.Groups[1].Value; $moves = [int]$mm.Groups[3].Value; $hold = [int]$mm.Groups[4].Value
  $rate = if ($f0 -ge 0 -and $f1 -ge $f0) { ($f1 - $f0) / [double]$Round } else { -1 }
  if ($rate -gt $maxRate) { $maxRate = $rate }
  if ($moves -gt 0) { $moved++ }
  $rng = [regex]::Match($w, 'range x (\d+)\.\.(\d+)\s+y (\d+)\.\.(\d+)')
  $rec = [ordered]@{ at = (Get-Date -Format 'HH:mm:ss'); round = $r; frames = $f1; frames_per_s = [math]::Round($rate, 2); samples = $samples; moves = $moves; left_held = $hold; range = $(if ($rng.Success) { ($rng.Value -replace '\s+', ' ') } else { '' }) }
  Add-Content -Path $jsonl -Value ($rec | ConvertTo-Json -Compress)
  Write-Output ('round ' + $r + ': ' + $rate.ToString('0.0') + ' frames/s, ' + $moves + ' cursor moves of ' + $samples + $(if ($hold) { ', left held ' + $hold } else { '' }))
  if ($AutoRelease -and $samples -ge 5 -and $hold -eq $samples -and $rate -lt 5) {
    Write-Output '  left button held with nothing on the glass: posting the button-ups'
    Write-Output ('  ' + ((Board '/Users/Shared/piano-pointer release') -replace '\s+', ' '))
    $releases++
  }
}
$state = 'no finger seen'; $why = 'the glass never announced more than ' + $maxRate.ToString('0.0') + ' frames/s in ' + $Rounds + ' rounds of ' + $Round + ' s (rest is about 0.65/s, a finger is about 79/s), so nobody touched it'
if ($maxRate -gt 5 -and $moved -gt 0) { $state = 'alive'; $why = $maxRate.ToString('0.0') + ' frames/s at best with the cursor window moving in ' + $moved + ' rounds: the glass, the driver and macOS all follow a finger' }
elseif ($maxRate -gt 5) { $state = 'frames-without-pointer'; $why = $maxRate.ToString('0.0') + ' frames/s at best and the cursor window never moved: the frames reach PianoTouch and stop before WindowServer' }
elseif ($moved -gt 0) { $state = 'pointer-without-frames'; $why = 'the cursor window moved in ' + $moved + ' rounds while the glass stayed at rest: something other than the panel is driving the pointer' }
$verdict = [ordered]@{ at = (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'); tag = $Tag; rounds = $Rounds; round_s = $Round;
                       max_frames_per_s = [math]::Round($maxRate, 2); rounds_with_moves = $moved; releases = $releases;
                       state = $state; why = $why; samples = $jsonl }
$json = $verdict | ConvertTo-Json -Compress
[IO.File]::WriteAllText((Join-Path (Get-Location) ('logs\touch-' + $Tag + '-passive.json')), $json)
Write-Output ('passive touch watch: ' + $state.ToUpper() + ' - ' + $why)
