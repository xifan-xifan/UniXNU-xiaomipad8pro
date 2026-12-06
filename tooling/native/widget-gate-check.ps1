# What chronod itself says about the desktop plates, and the same question asked of a stock Mac.
#
# Why a second tool: widget-host-check.ps1 grades the plate from a screenshot and from whether the widget extension is
# running. The process count is a symptom. chronod records the gate in its own log: a placed entry is added
# "Marked as state: blocked" and every timeline reload for it is rejected before the provider is asked, so the extension
# is never launched and the plate can only ever draw placeholder art. This tool splits timeline.store reload successes
# from placeholder.store reload successes, counts the rejections, and names the placed families.
# Control, a stock MacBook Pro on 27.2.1 (ssh mac-lan, sudo log show --last 3h): TS_OK 2, REJECT 0, BLOCKED 0, PKFAIL 0.
# A board boot (4h window) reads: TS_OK 0, PS_OK 303, REJECT 18, BLOCKED 18, PKFAIL 56.
# The gate has a cause, and it is in the same log: KB1 asks the iOS keybag whether it unlocked this boot. Board: false, KB2 unknown, KB3 ClassD.
# Control Mac (27.2.1): true, inGracePeriod, ClassA. An entry whose widget asks for data protection stays blocked until that flips.
# See docs/results-2026-12-07-the-three-desktop-plates-are-blocked-in-chronod-before-the-provider-is-ever-asked.md.
#
#   tooling/native/widget-gate-check.ps1                 # last 5 minutes; restart chronod if nothing was added in them
#   tooling/native/widget-gate-check.ps1 -Minutes 240    # the whole boot window (log show costs about 2 min on the board)
#   tooling/native/widget-gate-check.ps1 -Mac            # ask the stock Mac instead of the board
param([string]$Board = '192.168.31.98', [int]$SshPort = 2222, [string]$Key = 'retained\backups\usb-dev-key\dev2',
      [int]$Minutes = 5, [string]$Log = '', [switch]$Mac)
$ErrorActionPreference = 'Continue'
Set-Location (Join-Path $PSScriptRoot '..\..')
$KH = $env:TEMP + '\piano-known-hosts'
$UKH = '-oUserKnownHostsFile=' + $KH
if ($Mac) {
  $SSHA = @('-n','-o','BatchMode=yes','-o','LogLevel=ERROR','-o','ConnectTimeout=10')
  $SCPA = @('-o','BatchMode=yes','-o','LogLevel=ERROR')
  $DEST = 'mac-lan'; $SUDO = 'sudo '
} else {
  $SSHA = @('-n','-p',"$SshPort",'-i',$Key,'-o','StrictHostKeyChecking=no',$UKH,'-o','BatchMode=yes','-o','LogLevel=ERROR','-o','ConnectTimeout=10')
  $SCPA = @('-i',$Key,'-P',"$SshPort",'-o','StrictHostKeyChecking=no',$UKH,'-o','LogLevel=ERROR')
  $DEST = 'root@' + $Board; $SUDO = ''
}
if (-not $Log) { $Log = 'logs\' + (Get-Date -Format 'HHmm') + '-widget-gate.log' }
function L([string]$m) { $line = (Get-Date -Format 'HH:mm:ss') + ' | ' + $m; Add-Content -Path $Log -Value $line; Write-Host $line }
function SH([string]$c) { ((& ssh @SSHA $DEST $c 2>&1) | ForEach-Object { "$_" }) }
if ((SH 'echo WG_UP') -notmatch 'WG_UP') { L 'FAIL: the host does not answer ssh'; exit 2 }
$asset = Join-Path $PSScriptRoot 'assets\widget-gate.sh'
$local = Join-Path $env:TEMP 'piano-widget-gate.sh'
$tmp = '/tmp/piano-widget-gate.sh'
function RunGate([int]$win) {
  $text = [IO.File]::ReadAllText($asset) -replace "`r`n", "`n"
  $text = $text.Replace('__WIN__', "$win" + 'm').Replace('__SUDO__', $SUDO)
  [IO.File]::WriteAllText($local, $text)
  $null = (& scp @SCPA $local ($DEST + ':' + $tmp) 2>&1)
  $o = ((SH ('sh ' + $tmp)) | Where-Object { $_ -match '^(LINES|ADDS|BLOCKED|RELOADSTATE|REJECT|TS_OK|PS_OK|PKFAIL|HOSTS|KB1|KB2|KB3|PLACED) ' }) -join "`n"
  foreach ($l in ($o -split "`n")) { if ($l.Trim()) { L $l.Trim() | Out-Null } }
  return $o
}
$out = RunGate $Minutes
if (([regex]::Match($out,'ADDS (\d+)').Groups[1].Value) -eq '0' -and -not $Mac) {
  L 'no entry was added in that window, so chronod is restarting to make it add them again'
  $null = (SH 'pkill -x chronod; sleep 8')
  $out = RunGate ([Math]::Max($Minutes, 3))
}
function Num([string]$t, [string]$k) { ([regex]::Match($t, $k + ' (\d+)').Groups[1].Value) }
$ts = Num $out 'TS_OK'; $ps = Num $out 'PS_OK'; $rj = Num $out 'REJECT'; $bl = Num $out 'BLOCKED'; $pk = Num $out 'PKFAIL'
if (([int]$bl -gt 0) -and ([int]$rj -gt 0) -and ([int]$ts -eq 0)) {
  L ('verdict: BLOCKED AT THE GATE - ' + $bl + ' entries marked blocked, ' + $rj + ' initial reloads rejected, ' + $ps + ' placeholder reload successes against ' + $ts + ' timeline reload successes, so the provider is never asked and the plate cannot show anything but placeholder art')
} elseif ([int]$ts -gt 0) {
  L ('verdict: THE GATE IS OPEN - ' + $ts + ' timeline reloads succeeded in this window, blocked ' + $bl + ', rejected ' + $rj)
} elseif ([int]$bl -gt 0) {
  L ('verdict: BLOCKED WITH A CAUSE - ' + $bl + ' entries blocked while the keybag says ' + (Num $out 'KB1') + ' / ' + (Num $out 'KB2') + ' / ' + (Num $out 'KB3') + '; a stock Mac reads true / inGracePeriod / ClassA and its timeline reloads succeed')
} else {
  L ('verdict: nothing to read in this window - rerun with -Minutes covering the boot; placeholder successes ' + $ps + ', sqlite primary-key failures ' + $pk)
}
