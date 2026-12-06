# Does this boot decode the glass the way this unit is mounted? A person is not needed to answer that.
#
#   tooling/native/touch-flip-check.ps1                     # read the boot's own line and grade it
#   tooling/native/touch-flip-check.ps1 -Board 192.168.31.98 -Tag ul105wdt
#
# Why this exists: the owner has reported "the touch is upside down again" three times, and the only recorded check for it was a
# finger at the top edge and another at the bottom (tooling/native/touch-axis-probe.ps1 -Judge), which an unattended pass can never
# run. Kernel injection cannot answer it either: machdep.piano_touch_inject enters as decoded panel frames, after the flip
# (docs/results-2026-12-04-scripted-touch-contacts-are-panel-pixels-so-the-injection-round-mirrors-nothing.md).
#
# What can answer it is the driver's own line, printed once per boot with its reasoning:
#   orientation: flip X 0, Y 1 (auto by the build; panel BOE by calibration), position ...   (PianoTouch.cpp:2360)
# This unit is BOE and mounted so that panel Y is the reverse of the matrix's row order - the owner at level 2 on 2026-11-11,
# the same inversion piano's Ubuntu needed per-device invert_y for, and compiled in here as PIANO_TOUCH_INVERT_Y=1
# (docs/drivers/touch.md, Orientation row). So the invariant is Y flipped and X not: X is never flipped on this panel.
# A boot that resolves the panel as CSOT, or loses the build's override or the calibration's, prints Y 0 - which is the regression.
param([string]$Board = '192.168.31.98', [int]$SshPort = 2222, [string]$Key = 'retained\backups\usb-dev-key\dev2',
      [string]$Tag = 'flipcheck', [string]$Log = '')
$ErrorActionPreference = 'Continue'
Set-Location (Join-Path $PSScriptRoot '..\..')
if (-not $Log) { $Log = 'logs\' + $Tag + '-flipcheck.log' }
function L($m) { $line = ('{0:HH:mm:ss} | {1}' -f (Get-Date), $m); Add-Content -Path $Log -Value $line; Write-Output $line }
function Str($b) { ($b | ForEach-Object { "$_" }) -join ' ' }
function Board($c) { Str (& ssh -n -p $SshPort -i $Key -o StrictHostKeyChecking=no -o UserKnownHostsFile=$env:TEMP\piano-known-hosts -o BatchMode=yes -o LogLevel=ERROR -o ConnectTimeout=10 -o ServerAliveInterval=5 -o ServerAliveCountMax=3 "root@$Board" $c 2>&1) }

# --- the flip verdict (host-tested: tooling/native/tests/test-flipcheck-verdict.ps1) ---
# The unit's truth, once, from the owner and the build: Y reversed, X never.
function FlipVerdict([string]$line, [string]$stage) {
  if (-not $line) {
    $why = if ($stage) { 'no orientation line for this boot, and piano-touch-stage is ' + $stage + ': the driver never reached the glass' }
            else { 'no orientation line for this boot and no piano-touch-stage either: PianoTouch is not in the IORegistry' }
    return @{ State = 'FAIL'; Why = $why; Quote = $(if ($line) { $line } else { 'piano-touch-stage: ' + $stage }) }
  }
  $m = [regex]::Match($line, 'flip X (\d), Y (\d)')
  if (-not $m.Success) { return @{ State = 'FAIL'; Why = 'the orientation line is not the shape this check reads'; Quote = $line } }
  $x = [int]$m.Groups[1].Value; $y = [int]$m.Groups[2].Value
  if ($x -eq 0 -and $y -eq 1) { return @{ State = 'PASS'; Why = 'Y reversed and X straight, as this BOE glass is mounted'; Quote = $line } }
  $what = if ($y -ne 1) { 'decodes Y as the processor gives it, so a tap near the top lands at the bottom' } else { 'flips X, which this panel is never mounted to need' }
  return @{ State = 'FAIL'; Why = ('the boot ' + $what + ' - ' + $line); Quote = $line }
}
# --- end of the flip verdict ---

# No double quotes anywhere in this one: Windows OpenSSH drops them at the argument boundary, so the remote grep used to
# receive `grep -a -m2 orientation: flip` and answer "flip: No such file or directory" (2026-12-05 22:55:16), which this check
# reported as an unreadable orientation line. `orientation:` needs no quoting and -m1 stops at the first hit.
$found = Board 'log show --style compact --last boot 2>&1 | grep -a -m1 flip.X'
# The driver prints the line to the serial console, and the on-board unified log never carries it (measured 0 matches
# on a boot the resident capture recorded in full), so the capture on the host is the primary source and log show is the
# fallback: newest resident file first, last match wins, which is the newest boot the capture covers.
if (-not $found) {
  foreach ($x in @(Get-ChildItem 'logs\usb-console\resident\com-*.log' -EA SilentlyContinue | Sort-Object LastWriteTime -Descending | Select-Object -First 4)) {
    $hit = Select-String -Path $x.FullName -Pattern 'PianoTouch: orientation: flip X' -EA SilentlyContinue | Select-Object -Last 1
    if ($hit) { $found = ($hit.Line -replace '\s+', ' ').Trim(); L ('console: ' + $x.Name + ' line ' + $hit.LineNumber); break }
  }
}
$stage = (Board 'ioreg -n PianoTouch -c PianoTouch -o plane 2>/dev/null | grep -a piano-touch-stage | head -1') -replace '\s+', ' '
$v = FlipVerdict $found $stage
L ('FLIPCHECK: ' + $v.State + ' - ' + $v.Why)
L ('evidence: ' + $v.Quote)
L ('stage line: ' + $(if ($stage) { $stage } else { '(none)' }))
if ($v.State -eq 'PASS') { exit 0 }
exit 3