# Does a desktop widget have content, and does that content reach the panel? Ask in one line, with no hand on the tablet.
#
# Why the question had to be re-asked: the plate used to be read as a paint problem ("everything translucent is missing"). It is not -
# what the desktop shows is ChronoCore's own placeholder art (a dashed grid and a circle with a minus), which is what appears when no
# timeline ever arrived. And the earlier reading that WidgetRenderer is simply absent from our image was wrong as well: a stock Mac on
# 27.2.1 carries the same CoreServices and PrivateFrameworks widget inventory and has no Default-domain WidgetRenderer either
# (docs/results-2026-12-06-the-widget-content-host-is-the-extension-itself-and-the-calendar-is-stuck-on-app-intents-defaults.md).
# On macOS the content host is the widget's own .appex process, so this tool counts that, asks the supply side (seserviced, which
# answers chronod's App Intent default-value connection on the Mac), and grades the plate from the panel shot, not from a process name.
#
#   tooling/native/widget-host-check.ps1                      # count the host, report the supply, shoot the plate, grade the ink
#   tooling/native/widget-host-check.ps1 -Fix                 # also start seserviced, restart chronod, and ask again after -WaitS
#   tooling/native/widget-host-check.ps1 -Rect 60,160,180,240 -InkFloor 4000
param([string]$Board = '192.168.31.98', [int]$SshPort = 2222, [string]$Key = 'retained\backups\usb-dev-key\dev2',
      [string]$Tag = 'widgethost', [string]$Rect = '60,160,180,240', [int]$InkFloor = 4000,
      [string]$OutDir = 'out\shots', [string]$Log = '', [switch]$Fix, [switch]$Motion, [int]$WaitS = 75, [int]$ShotTries = 6)
$ErrorActionPreference = 'Continue'
Set-Location (Join-Path $PSScriptRoot '..\..')
$UKH = '-oUserKnownHostsFile=' + $env:TEMP + '\piano-known-hosts'
$KH = $env:TEMP + '\piano-known-hosts'
$SSH = @('-n','-p',"$SshPort",'-i',$Key,'-o','StrictHostKeyChecking=no',$UKH,'-o','BatchMode=yes','-o','LogLevel=ERROR','-o','ConnectTimeout=10','-o','ServerAliveInterval=5','-o','ServerAliveCountMax=2')
if (-not $Log) { $Log = 'logs\' + $Tag + '-widget-host.log' }
function L([string]$m) { $line = (Get-Date -Format 'HH:mm:ss') + ' | ' + $m; Add-Content -Path $Log -Value $line; $line }
function SH([string]$c) { ((& ssh @SSH ('root@' + $Board) $c 2>&1) | ForEach-Object { "$_" }) }
# Windows OpenSSH drops the remote double quotes at the argument boundary (the same shape touch-flip-check records),
# which tore the printf format into words and left %s in the row. Count each host one ssh word at a time, with no
# quoting on the remote side at all, and keep the calendar=/chronod=/notify=/seservice= keys the grader matches.
function Hosts {
  $out = @()
  foreach ($pair in @('calendar=CalendarWidgetExtension', 'chronod=chronod', 'notify=NotificationCenter', 'seservice=seserviced')) {
    $k, $p = $pair.Split('=')
    $n = ((SH ('pgrep -x ' + $p + ' | wc -l')) -join '').Trim()
    if (-not $n) { $n = 0 }
    $out += ($k + '=' + $n)
  }
  ($out -join ' ') + "`n"
}
if ((SH 'echo WH_UP') -notmatch 'WH_UP') { L 'FAIL: the board does not answer ssh'; exit 2 }
L ('hosts: ' + (Hosts).Trim())
# The supply side. On the Mac the App Intent default values a widget timeline needs are answered by /usr/libexec/seserviced; the job
# has never been spawned here, so an intent-backed timeline sits on a 30 s timeout and chronod parks the widget instead of retrying.
$svc = ((SH 'launchctl print gui/501/com.apple.seserviced 2>/dev/null') -join "`n")
$svcState = if ($svc -match '(?m)^\s*state = (.+)$') { $Matches[1].Trim() } else { 'not registered' }
L ('supply: ' + ((SH 'ls -l /usr/libexec/seserviced 2>&1 | head -1') -join ' ').Trim() + '; launchd state=' + $svcState)
if ($Fix) {
  $askedHosts = (Hosts)
  $cal0 = 0
  if ($askedHosts -match 'calendar=\s*(\d+)') { $cal0 = [int]$Matches[1] }
  L ('supply: asked launchd for it: ' + (((SH 'launchctl kickstart gui/501/com.apple.seserviced 2>&1 | head -2; sleep 2') -join ' ').Trim() + ' | ' + $askedHosts.Trim()))
  $mach = ((SH 'launchctl print gui/501/com.apple.seserviced 2>/dev/null | grep -i -A2 mach') -join ' ') -replace '\s+', ' '
  if ($mach.Length -gt 220) { $mach = $mach.Substring(0, 220) }
  L ('supply: the job advertises:' + $mach)
  if ($cal0 -gt 0) {
    # The extension was already running when the fix was asked for, which means the chain that feeds the plate is alive.
    # Restarting chronod then takes the extension with it and nothing brings it back on its own: ul237-wh (2026-12-12
    # 02:59:04) went from calendar=1 to calendar=0 on the pkill, and nine minutes later it was still 0, so the leg that was
    # meant to measure a plate ended up unable to. A fix does not get to destroy the thing it is grading.
    L ('supply: the content host is already up (' + $askedHosts.Trim() + '), so chronod is left alone and the plate is graded as it stands')
  } else {
    L ('supply: gave chronod a reason to retry: ' + (((SH 'pkill -x chronod; sleep 3') -join ' ').Trim() + ' | ' + (Hosts).Trim()))
    L ('supply: waiting up to ' + $WaitS + ' s for the extension to come back before anything is graded from the panel')
    $until = (Get-Date).AddSeconds($WaitS)
    $cal1 = 0; $waited = 0
    while ((Get-Date) -lt $until) {
      Start-Sleep -Seconds 10; $waited += 10
      $probe = (Hosts)
      $cal1 = 0
      if ($probe -match 'calendar=\s*(\d+)') { $cal1 = [int]$Matches[1] }
      if ($cal1 -gt 0) { break }
    }
    if ($cal1 -gt 0) { L ('supply: the extension is back after ' + $waited + ' s, so the plate can be graded') }
    else { L ('supply: the extension has not returned in ' + $waited + ' s, so a placeholder measurement is all this leg can offer') }
  }
  L ('hosts after the fix: ' + (Hosts).Trim())
  $hosts = (Hosts)
} else { $hosts = (Hosts) }
if (-not (Test-Path $OutDir)) { New-Item -ItemType Directory -Path $OutDir | Out-Null }
$shot = Join-Path $OutDir ($Tag + '-desktop.png')
if (Test-Path $shot) { Remove-Item $shot -Force }
$remote = '/tmp/' + $Tag + '.png'
# The plate has to be on the panel at the moment of the shot. A quiet desktop hands the panel back to the boot framebuffer
# between latches, gop-shot answers source=boot, and the ink count then measures a black frame and says the content never
# arrived. Marking the machine user-active (the same trick control-on-panel-check.ps1 uses for its burst) and retrying gives
# the compositor a reason to latch, and a panel that was never live stops the leg with its own verdict.
$motionFlag = if ($Motion) { '--motion ' } else { '' }
$live = $false
for ($try = 1; $try -le $ShotTries; $try++) {
  $out = ((SH ('caffeinate -u -t 3 >/dev/null 2>&1; /usr/local/bin/gop-shot ' + $motionFlag + $remote + ' 2>&1 | head -1')) -join ' ')
  $idle = ((SH ('sysctl -n machdep.piano_dpu_idle_state 2>&1 | tr -s "\n" " "')) -join '').Trim()
  L ('shot try ' + $try + ': ' + $out + ' idle=' + $idle)
  # allzero=1 is a torn read of a page nobody has written: it is a black frame, and the ink count would blame the widget for it.
  if ($out -match 'source=(flip|torn)' -and $out -notmatch 'allzero=1') { $live = $true; break }
  Start-Sleep -Seconds 2
}
if (-not $live) { L ('FAIL: the panel never showed the compositor - no live flip target in ' + $ShotTries + ' tries, so the plate is ungraded rather than blank'); exit 7 }
& scp -i $Key -P $SshPort -o StrictHostKeyChecking=no -oUserKnownHostsFile=$KH -o LogLevel=ERROR ('root@' + $Board + ':' + $remote) $shot 2>&1 | Out-Null
if (-not (Test-Path $shot)) { L 'FAIL: no panel shot'; exit 5 }
# What a plate with no content measured on this unit: the placeholder's own dashed grid scored ink 2367 in the default rectangle
# (out/shots/glass-desk1.png at 22:32), so -InkFloor 4000 sits above the placeholder and below drawn content, which the tool's own
# docstring puts in the thousands. Re-measure this if the plate art ever changes.
$ink = (& python tooling\native\widget-ink.py $shot --rect $Rect 2>&1) -join ' '
L ('ink in ' + $Rect + ': ' + $ink)
$cal = '0'
if ($hosts -match 'calendar=\s*(\d+)') { $cal = $Matches[1] }
$hasink = ([regex]::Match($ink, 'ink[^0-9]*(\d+)').Groups[1].Value)
if (-not $hasink) { $hasink = '0' }
if ($cal -eq '0') { L 'verdict: NO SUPPLY - CalendarWidgetExtension is not running, so the plate can only show ChronoCore placeholder art (the extension itself is the content host on macOS)' }
elseif ([int]$hasink -lt $InkFloor) { L ('verdict: extension alive, ink ' + $hasink + ' under ' + $InkFloor + ' - the content is produced somewhere and does not reach the panel') }
else { L ('verdict: extension alive and ink ' + $hasink + ' - the widget content is on the panel') }
