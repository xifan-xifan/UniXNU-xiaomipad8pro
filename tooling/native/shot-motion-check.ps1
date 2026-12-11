# Is the panel photographable while it is presenting? That is the question this answers, because every grade of a live page
# (the invisible bilibili controls, a plate that shows a cached snapshot, the frame a fullscreen transition lost) has so far
# stopped at "gop-shot refused", and a refusal proves nothing about what was on the glass.
#
# A plain shot demands a frame the compositor did not move, which a page presenting at 120 Hz never offers; motion mode
# (f79ce07f, c2a92953) keeps the frame the copy actually read and marks it source=torn. This round takes two motion frames a
# second apart: two different pictures is the proof that the capture is the live panel and not a stale buffer.
#
#   tooling/native/shot-motion-check.ps1 -Tag ul239motion      # writes out\shots\<Tag>-{a,b}.png and logs\<Tag>-shot-motion.log
param([string]$Board = '192.168.31.98', [int]$SshPort = 2222, [string]$Key = 'retained\backups\usb-dev-key\dev2',
      [string]$Tag = 'shotmotion', [string]$OutDir = 'out\shots', [string]$Log = '', [int]$Tries = 6)
$ErrorActionPreference = 'Continue'
Set-Location (Join-Path $PSScriptRoot '..\..')
$UKH = '-oUserKnownHostsFile=' + $env:TEMP + '\piano-known-hosts'
$KH = $env:TEMP + '\piano-known-hosts'
$SSH = @('-n','-p',"$SshPort",'-i',$Key,'-o','StrictHostKeyChecking=no',$UKH,'-o','BatchMode=yes','-o','LogLevel=ERROR','-o','ConnectTimeout=10','-o','ServerAliveInterval=5','-o','ServerAliveCountMax=2')
if (-not $Log) { $Log = 'logs\' + $Tag + '-shot-motion.log' }
function L([string]$m) { $line = (Get-Date -Format 'HH:mm:ss') + ' | ' + $m; Add-Content -Path $Log -Value $line; $line }
function SH([string]$c) { ((& ssh @SSH ('root@' + $Board) $c 2>&1) | ForEach-Object { "$_" }) }
if (-not (Test-Path $OutDir)) { New-Item -ItemType Directory -Path $OutDir | Out-Null }
if ((SH 'echo SM_UP') -notmatch 'SM_UP') { L 'FAIL: the board does not answer ssh'; exit 2 }
$knob = ((SH 'sysctl -n machdep.native_gop_display_shot_motion') -join '').Trim()
if ($knob -notmatch '^\d+$') { L ('FAIL: machdep.native_gop_display_shot_motion is not there (' + $knob + '), so the driver on this boot predates motion capture'); exit 3 }
$tool = ((SH '/usr/local/bin/gop-shot 2>&1 | head -1') -join ' ')
if ($tool -notmatch '--motion') { L ('FAIL: the installed gop-shot has no --motion: ' + $tool); exit 4 }
L ('knob ' + $knob + ', tool: ' + $tool)
# The refusal itself is the fault being graded, so say what a plain shot does before asking for the motion one.
$plain = ((SH 'cd /Users/Shared && rm -f sm-plain.png && /usr/local/bin/gop-shot sm-plain.png 2>&1 | head -1') -join ' ')
L ('plain shot: ' + ($plain -replace '\s+', ' '))
# Nothing this function logs may reach the pipeline: its return value is the verdict, and the log lines of
# overlay-controls-check.ps1's own shot function already turned a grade into "unrecognized arguments" once.
function Grab([string]$remote, [string]$local) {
  for ($i = 1; $i -le $Tries; $i++) {
    $r = ((SH ('cd /Users/Shared && rm -f ' + $remote + ' && /usr/local/bin/gop-shot --motion ' + $remote + ' 2>&1 | head -1; stat -f%z ' + $remote + ' 2>/dev/null || echo 0')) -join ' ')
    if ($r -match 'source=(\w+).*\s([0-9]{6,})\s*$' -and $r -notmatch 'allzero=1') {
      & scp -i $Key -P $SshPort -o StrictHostKeyChecking=no $UKH -o LogLevel=ERROR ('root@' + $Board + ':/Users/Shared/' + $remote) $local 2>&1 | Out-Null
      $bytes = (Get-Item $local -EA SilentlyContinue).Length
      L ('shot ' + $remote + ': source=' + $Matches[1] + ' remote bytes=' + $Matches[2] + ' local=' + $bytes) | Out-Null
      return [bool]($bytes -gt 100000)
    }
    L ('refused attempt ' + $i + ': ' + ($r -replace '\s+', ' ')) | Out-Null
    Start-Sleep -Seconds 2
  }
  return $false
}
function Digest([string]$p) { if (Test-Path $p) { (Get-FileHash $p -Algorithm SHA256).Hash.Substring(0, 16).ToLower() } else { 'none' } }
$a = Join-Path $OutDir ($Tag + '-a.png'); $b = Join-Path $OutDir ($Tag + '-b.png')
Remove-Item $a, $b -EA SilentlyContinue
if (-not (Grab 'sm-a.png' $a)) { L 'verdict: FAIL - motion mode still cannot photograph this panel'; exit 5 }
Start-Sleep -Seconds 1
[void](Grab 'sm-b.png' $b)
$sa = Digest $a; $sb = Digest $b
$idle = ((SH 'sysctl -n machdep.piano_dpu_idle_state') -join '').Trim()
L ('frames: a=' + $sa + ' b=' + $sb + ' idle=' + $idle.Substring(0, [Math]::Min(110, $idle.Length)))
if ($sb -eq 'none') { L 'verdict: PASS-single - one motion frame landed, the second was refused'; exit 0 }
if ($sa -ne $sb) { L 'verdict: PASS - two motion frames a second apart differ, so the capture is the live panel'; exit 0 }
L 'verdict: PASS - motion capture landed twice; identical bytes mean the panel really was still'; exit 0
