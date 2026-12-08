<#
.SYNOPSIS
Read what the pointer costs the panel, and whether the DPU's own cursor plane ever latches.

.DESCRIPTION
The owner's complaint is lag and a screen that flickers while the pointer is dragged, and the counters say why: the glyph
never reaches the DPU's cursor stage, so WindowServer's pointer update is answered with a whole-panel copy (20.6 ms mean
against an 8.3 ms budget at 120 Hz). One boot of ul177 read 434 of 440 fallbacks as cursor refusals, all of them
quiet-glyph-off-stage, with cursor_plane=on plane_swaps=0 refusals=route=420.

This round makes the pointer move over the gadget's HID function (tooling/native/win-hid-input.py, package/PianoDwc3/HidInput.h)
and reads the two reports before and after: machdep.piano_dpu_direct_scanout and the driver's own "flip mode:" line. It passes
only when plane_moves grows, which is the one thing that says the glyph reached the panel's own plane.

  tooling/native/cursor-plane-round.ps1 [-Tag cp1] [-Moves 6] [-Steps 16] [-Port COM7] [-Board <addr>]

A resident console capture holds the CDC ports, so the HID port is taken behind logs\usb-console\.busy the way
tooling/native/board-address.ps1 does; without that marker the round fails on "Access to the path 'COM7' is denied".
#>
[CmdletBinding()]
param([string]$Board = '', [int]$SshPort = 2222, [string]$Tag = 'cp', [int]$Moves = 6, [int]$Steps = 16,
      [string]$Port = 'COM7', [int]$SettleS = 65)
$ErrorActionPreference = 'Continue'
Set-Location (Join-Path $PSScriptRoot '..\..')
$LOG = "logs\cursor-plane-$Tag-$(Get-Date -Format 'HHmmss').log"
function L([string]$m) { $line = (Get-Date -Format 'HH:mm:ss') + ' | ' + $m; Add-Content -Path $LOG -Value $line; $line }
$KEY = 'retained\backups\usb-dev-key\dev2'
$UKH = Join-Path $env:TEMP 'piano-known-hosts'
$root = Split-Path $PSScriptRoot | Split-Path
$pause = Join-Path (Join-Path $root 'logs\usb-console') '.busy'
$script:Addr = $Board.Trim()
function Ask-Addr { (& powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $PSScriptRoot 'board-address.ps1') -Address 2>&1) }
function Board($c) { (((& ssh -n -p $SshPort -i $KEY -o StrictHostKeyChecking=no -o UserKnownHostsFile=$UKH -o BatchMode=yes -o LogLevel=ERROR -o ConnectTimeout=12 root@$script:Addr $c 2>&1) | ForEach-Object { "$_" }) -join ' ') }
# PowerShell 5.1 drops the double quotes when it hands an argument to ssh, so a remote command with quoting or parentheses
# arrives as a syntax error (it did, on the first run of this round). Keep the remote side quote-free and filter here.
function Counters { Board 'sysctl -n machdep.piano_dpu_direct_scanout 2>&1' }
function Terms([string]$text) { ((($text -split ' ') | Where-Object { $_ -match '^(hits|fallbacks|cursor|quiet-|layout-miss|layout-last)' }) -join ' ') }
# The snapshot carries the route proof's own verdict, so the round records the reason and not only the counters: it says
# proved, or names the term with the want/got pair behind it. Grep stays quote-free because PowerShell 5.1 drops quotes.
function RouteLine { Board 'sysctl -n machdep.piano_dpu_snapshot 2>&1 | grep cursor.route' }
# The flip stats line is the reporter's periodic one, and it only reprints when a counter changed or 60 s passed, so the settle after the last move has to outlast that period or the round compares a stale line.
function FlipLine { $t = Board 'log show --last 4m --style compact 2>/dev/null | grep flip | grep plane_moves | tail -1'
                    $i = $t.IndexOf('flip mode: '); if ($i -ge 0) { $t.Substring($i + 11) } else { $t } }
function Pick([string]$text, [string]$name) { $m = [regex]::Match($text, [regex]::Escape($name) + '=([0-9]+)'); if ($m.Success) { [int64]$m.Groups[1].Value } else { -1 } }
function Hid([string[]]$args_) {
  $out = (& python (Join-Path $PSScriptRoot 'win-hid-input.py') '--port' $Port @args_ 2>&1) | ForEach-Object { "$_" }
  ($out -join ' ')
}
if (-not $script:Addr) {
  $a = ((Ask-Addr) | ForEach-Object { "$_" } | Where-Object { $_ -match '^\s*\d+\.\d+\.\d+\.\d+\s*$' } | Select-Object -First 1)
  if (-not $a) { L 'FAIL: no address from the root pipe'; exit 1 }
  $script:Addr = $a.Trim()
}
L ('board: ' + $script:Addr + ', ' + $Moves + ' pointer round trips of ' + $Steps + ' steps on ' + $Port)
$before = Counters
$flipBefore = FlipLine
L ('route before: ' + (RouteLine))
L ('before: ' + (Terms $before))
L ('flip before: ' + $flipBefore)
New-Item -ItemType File -Force -Path $pause | Out-Null
try {
  Start-Sleep -Seconds 2                       # the resident capture needs a beat to let go of the port
  L ('hid park: ' + (Hid @('move', '-4000', '-4000', '--steps', '40')))
  for ($i = 1; $i -le $Moves; $i++) {
    $a = Hid @('move', '160', '120', '--steps', "$Steps")
    $b = Hid @('move', '-160', '-120', '--steps', "$Steps")
    L ('move ' + $i + ': ' + $a + ' | ' + $b)
  }
  Start-Sleep -Seconds $SettleS
} finally {
  Remove-Item $pause -Force -ErrorAction SilentlyContinue
}
$after = Counters
$flipAfter = FlipLine
L ('route after: ' + (RouteLine))
L ('after: ' + (Terms $after))
L ('flip after: ' + $flipAfter)
$planeBefore = Pick $flipBefore 'plane_moves'; $planeAfter = Pick $flipAfter 'plane_moves'
if ($planeBefore -lt 0) {
  # A round run straight after a flash sits inside the log window of its own boot, so there is no earlier stats line to subtract -
  # and those counters are cumulative from boot, which makes the after line the whole difference. Say that instead of stopping:
  # ul182 at 16:54 read plane_moves=168 and refusals=route-bonded=2 with no shadow refusal at all, and the round called it
  # INCONCLUSIVE on a missing baseline.
  $bt = Board 'sysctl -n kern.boottime; date +%s'
  $mSec = [regex]::Match($bt, 'sec = (\d+)')
  $mNow = [regex]::Match($bt, '(\d{9,})\s*$')
  if ($mSec.Success -and $mNow.Success) {
    $age = [int64]$mNow.Groups[1].Value - [int64]$mSec.Groups[1].Value
    if ($age -ge 0 -and $age -lt 240) { $planeBefore = 0; L ('baseline: no earlier stats line, but the boot is ' + $age + ' s old and the counters are cumulative, so they started at zero') }
  }
}
if ($planeBefore -lt 0 -or $planeAfter -lt 0) { L 'VERDICT: INCONCLUSIVE - no flip stats line with plane_moves= yet, widen the log window'; exit 4 }
$hits = (Pick $after 'hits') - (Pick $before 'hits')
$quiet = (Pick $after 'quiet-glyph-off-stage') - (Pick $before 'quiet-glyph-off-stage')
$step = [regex]::Match($flipAfter, 'refusals=([^\n]*)').Groups[1].Value
$steps = (Pick $flipAfter 'plane_moves')
L ('pointer moved ' + ($planeAfter - $planeBefore) + ' on the panel plane, direct hits +' + $hits + ', glyph-off-stage +' + $quiet)
L ('refusals now: ' + $step)
if ($planeAfter -le $planeBefore) { L 'VERDICT: FAIL - the glyph still never reaches the DPU cursor plane'; exit 2 }
if ($hits -le 0) { L 'VERDICT: PARTIAL - the plane latches but direct scanout still takes no base'; exit 3 }
L 'VERDICT: PASS - the pointer moves on the panel plane and direct scanout hits'
