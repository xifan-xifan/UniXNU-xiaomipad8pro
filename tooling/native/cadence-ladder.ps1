# Cadence ladder: measure the frame rate the glass actually gets under each flip-mode setting, one stage at a time.
# The desktop's own cadence is the number the owner feels as smoothness (docs/drivers/native-gop-display.md 5a), and a
# live sysctl is the only way to compare settings without a flash, so every stage measures and the last stage restores.
#   tooling/native/cadence-ladder.ps1 [-Tag ul95] [-Seconds 30]
#   tooling/native/cadence-ladder.ps1 [-Tag ul107] -Churn [-Toggles 8] [-PeriodMs 4000]
#       -Churn replaces the static probe with the real fullscreen animation the owner called choppy, so a stage answers
#       "does this setting make the animation smoother" instead of "does it make a still page animate".
param([string]$Board = '192.168.31.98', [int]$SshPort = 2222, [string]$Tag = 'cadence', [int]$Seconds = 60,
      [switch]$Churn, [int]$Toggles = 8, [int]$PeriodMs = 4000)
# piano-frametime refuses --seconds below 60, and it exits with its usage line rather than measuring, so a shorter
# request would silently produce '0 presentations in 0.4 s' at every stage (logs/ul95now-cadence-ladder.log 02:25).
# In churn mode the stage is one round of the harness's own toggling, so its length comes from the harness instead.
if ($Churn) { $Seconds = [int](($Toggles * $PeriodMs / 1000.0) + 25) }
elseif ($Seconds -lt 60) { $Seconds = 60 }
$ErrorActionPreference = 'Continue'
Set-Location (Join-Path $PSScriptRoot '..\..')
$KEY = 'retained\backups\usb-dev-key\dev2'
$log = "logs\$Tag-cadence-ladder.log"
function L([string]$m) { $line = (Get-Date -Format 'HH:mm:ss') + ' | ' + $m; Add-Content -Path $log -Value $line; $line }
function Board([string]$c) {
  ((& ssh -n -p $SshPort -i $KEY -o StrictHostKeyChecking=no -o UserKnownHostsFile=$env:TEMP\piano-known-hosts -o BatchMode=yes -o LogLevel=ERROR `
        -o ConnectTimeout=15 -o ServerAliveInterval=5 -o ServerAliveCountMax=3 "root@$Board" $c 2>&1) | ForEach-Object { "$_" }) -join ' '
}
function Shown([string]$snap) { if ($snap -match 'clean: shown (\d+)') { return [int64]$Matches[1] } ; return -1 }
# Which of the four swap hops held a frame, by the same rule the fullscreen leg uses. The text is sliced out of that leg at
# run time so the two cannot drift, and its fixtures live with it (tooling/native/tests/test-fsleg-grader.ps1).
$leg = [IO.File]::ReadAllText('tooling\native\fullscreen-leg.ps1')
$hk = $leg.IndexOf('# --- the hop rule'); $hz = $leg.IndexOf('# --- end of the hop rule ---')
if ($hk -ge 0 -and $hz -gt $hk) { . ([scriptblock]::Create($leg.Substring($hk, $hz - $hk))) }
$READ = 'sysctl machdep.piano_dpu_clean_skip machdep.native_gop_flip_lossless'
$GUI = 'launchctl asuser 501 sudo -u piano '
$stages = @(
  @{ n = 'S1 as installed: direct flips'; s = 'sysctl machdep.piano_dpu_clean_skip=1; sysctl machdep.native_gop_flip_lossless=1' },
  @{ n = 'S2 every frame copied: flip_lossless=0'; s = 'sysctl machdep.native_gop_flip_lossless=0' },
  @{ n = 'S3 restored: direct flips'; s = 'sysctl machdep.native_gop_flip_lossless=1' }
)
L "=== cadence ladder $Tag on $Board, $(if ($Churn) { "$Toggles fullscreen toggles every $PeriodMs ms a stage" } else { "$Seconds s a stage (the probe animates its own window)" })"
foreach ($st in $stages) {
  if ($st.s) { [void](Board $st.s) }
  L ('STAGE ' + $st.n + ' -> ' + ((Board $READ) -replace '\s+', ' '))
  $ws0 = (Board 'ps -Ao pcpu,comm | awk ''/WindowServer/{print $1; exit}''')
  $g0 = Shown (Board 'sysctl -n machdep.piano_dpu_snapshot')
  $sw = [diagnostics.stopwatch]::StartNew()
  if ($Churn) {
    $cf = '/Users/Shared/' + $Tag + '-' + $st.n.Substring(0, 2) + '-churn.txt'
    $dead = [int](($Toggles * $PeriodMs / 1000.0) + 15)
    [void](Board ("cd /tmp; pkill -f piano-fs-loop 2>/dev/null; sleep 4; rm -f $cf $cf.out; " + $GUI + "sh -c 'cd /Users/Shared && (nohup /Users/Shared/piano-fs-loop -o $cf -w ""file:///Users/Shared/video-overlay-repro.html?pause=2000"" -n $Toggles -p $PeriodMs -d $dead -P </dev/null > $cf.out 2>&1 &)' ; echo started"))
    # Two things had to change here. The local shared its name with the [switch] -Churn parameter (PowerShell names
# are case-insensitive), so the string assignment threw a conversion
# error and left the read-back empty. And the loop runs detached, so the stage has to sit out its own
# toggles before reading the log: the first version catted it a few seconds after launching and reported
# "0 entered, 0 exited in 4.8 s" at every stage (ul149cad at 09:23), which measured a still desktop.
Start-Sleep -Seconds ([int]($Toggles * $PeriodMs / 1000.0))
$churnTxt = ((Board "cat $cf 2>/dev/null") -join ' ')
    $el = $sw.Elapsed.TotalSeconds
    $g1 = Shown (Board 'sysctl -n machdep.piano_dpu_snapshot')
    $ws1 = (Board 'ps -Ao pcpu,comm | awk ''/WindowServer/{print $1; exit}''')
    $ent = ([regex]::Matches($churnTxt, 'entered fullscreen')).Count
    $exi = ([regex]::Matches($churnTxt, 'exited fullscreen')).Count
    $dls = @([regex]::Matches($churnTxt, 'dl=([0-9.]+)') | ForEach-Object { [double]$_.Groups[1].Value } | Sort-Object)
    $dlm = if ($dls.Count) { [math]::Round($dls[[int]($dls.Count / 2)], 1) } else { -1 }
    $tms = @([regex]::Matches($churnTxt, 'transition \w+ (\d+) ms') | ForEach-Object { [int]$_.Groups[1].Value } | Sort-Object)
    $t50 = if ($tms.Count) { $tms[[int]($tms.Count / 2)] } else { -1 }
    $gline = if ($g0 -ge 0 -and $g1 -ge 0) { 'glass ' + ($g1 - $g0) + ' presentations = ' + [math]::Round((($g1 - $g0) / $el), 2) + ' Hz; ' } else { 'the counter is blind in this stage (a copy is not a presentation); ' }
    L ('   churn: ' + $ent + ' entered, ' + $exi + ' exited in ' + [math]::Round($el, 1) + ' s; ' + $gline + 'client display-link median ' + $dlm + ' over ' + $dls.Count + ' beats; transition p50 ' + $t50 + ' ms; WindowServer CPU ' + $ws0 + ' -> ' + $ws1 + ' %')
  } else {
    [void](Board ('cd /Users/Shared; ' + $GUI + '/Users/Shared/piano-frametime --fps 120 --seconds ' + $Seconds + ' --load 16 >/tmp/ft-' + $Tag + '-' + $st.n.Substring(0,2) + '.json 2>&1'))
    $el = $sw.Elapsed.TotalSeconds
    $g1 = Shown (Board 'sysctl -n machdep.piano_dpu_snapshot')
    $ws1 = (Board 'ps -Ao pcpu,comm | awk ''/WindowServer/{print $1; exit}''')
    if ($g0 -ge 0 -and $g1 -ge 0) {
      L ('   glass: ' + ($g1 - $g0) + ' presentations in ' + [math]::Round($el, 1) + ' s = ' + [math]::Round((($g1 - $g0) / $el), 2) + ' Hz; WindowServer CPU ' + $ws0 + ' -> ' + $ws1 + ' %')
    } else { L '   glass: no shown counter in the snapshot' }
  }
}
# The four hops, once the ladder is over: the driver reports every ten seconds of activity, so the newest reports cover the
# stages above, and this is what says whether a stage won frames from the panel or only moved the waiting somewhere else.
$hopFiles = @(Get-ChildItem 'logs\usb-console' -Filter '*.log' -Recurse -EA SilentlyContinue | Sort-Object LastWriteTime -Descending | Select-Object -First 3)
$hopLines = @($hopFiles | ForEach-Object { @((Select-String -Path $_.FullName -Pattern 'four hops of those swaps' -EA SilentlyContinue | Select-Object -Last 6)).Line })
if ($hk -ge 0 -and $hz -gt $hk) { $hop = HopRule ([string[]]$hopLines); L ($hop.Text + $(if ($hop.Why) { '; ' + $hop.Why } else { '' })) }
L 'ladder done; the installed set is back in place'
