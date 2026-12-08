# Does the display stop copying once WindowServer stops compressing? The 03:18 boot of ul189-cursorstats reads
#   machdep.piano_dpu_direct_scanout: hits=0 fallbacks=2343 ... format=1740 ... layout-last=&BGA planes=1 tiled=0 tile=0 comp=2
# which is one term: gopdirect::readableLinear wants compression 0 (GopDirectScanout.h:162), so every frame is composed by the copy
# thread at a mean 20.6 ms against an 8.3 ms budget. The plugin already asks CoreAnimation for plain rows - but inside a *client*
# (NativeAdrenoMetalPlugin.mm:337, and /private/var/ngpu/debug has a census for Finder, ControlCenter, loginwindow and the probes,
# none for WindowServer), so the display server keeps Apple-compressed buffers. This round writes what the plugin cannot reach:
# the preference in the domains the display server actually reads, restarts it, and asks the driver whether the term cleared.
#   tooling/native/compression-off-round.ps1              # write the prefs, restart the display server, grade the counters
#   tooling/native/compression-off-round.ps1 -Revert      # delete both keys, restart again, print the counters
param([string]$Board = "", [int]$SshPort = 2222, [switch]$Revert, [int]$Settle = 45, [int]$Load = 60)
$ErrorActionPreference = "Continue"
$D = Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
Set-Location $D
$KEY = Join-Path $D "retained\backups\usb-dev-key\dev2"
$log = Join-Path $D ("logs\compression-off-" + (Get-Date -Format "MMdd-HHmmss") + ".log")
function L([string]$m) { Add-Content -Path $log -Encoding ascii -Value ((Get-Date -Format "HH:mm:ss") + " | " + $m) }
function Raw([string]$c) { (ssh -i $KEY -p $SshPort -o StrictHostKeyChecking=no -o UserKnownHostsFile=$env:TEMP\piano-known-hosts -o BatchMode=yes -o LogLevel=ERROR -o ConnectTimeout=10 root@$Board $c 2>&1) -join " " }
function Board([string]$c) { (Raw $c) -replace "\s+", " " }
function Counters { Board "sysctl -n machdep.piano_dpu_direct_scanout 2>&1" }
function Term([string]$text, [string]$name) { $m = [regex]::Match($text, ("(^| )" + $name + "=(\d+)")); if ($m.Success) { return [int]$m.Groups[2].Value } return -1 }
function Prefs { (Board "defaults read -g CAEnableFramebufferCompression 2>&1 | tail -1; defaults read /Library/Preferences/.GlobalPreferences CAEnableFramebufferCompression 2>&1 | tail -1") }
if (-not $Board) { $Board = ((& (Join-Path $PSScriptRoot "board-address.ps1") 2>$null) | Out-String).Trim() -split " " | Select-Object -First 1 }
L ("=== compression-off on " + $Board + " (revert: " + [bool]$Revert + ") ===")
$before = Counters
if (-not $before) { L "counters: nothing back from the board"; exit 1 }
L ("before: " + $before)
L ("prefs before: " + (Prefs))
if ($Revert) {
  L ("revert: " + (Board "launchctl asuser 501 launchctl unsetenv CA_DISABLE_FRAMEBUFFER_COMPRESSION 2>&1 | tail -1; defaults delete -g CAEnableFramebufferCompression 2>&1 | tail -1; defaults delete /Library/Preferences/.GlobalPreferences CAEnableFramebufferCompression 2>&1 | tail -1"))
} else {
  L ("write: " + (Board "defaults write -g CAEnableFramebufferCompression -bool NO; defaults write /Library/Preferences/.GlobalPreferences CAEnableFramebufferCompression -bool NO; launchctl setenv CA_DISABLE_FRAMEBUFFER_COMPRESSION 1; launchctl asuser 501 launchctl setenv CA_DISABLE_FRAMEBUFFER_COMPRESSION 1; echo written"))
}
L ("prefs after write: " + (Prefs))
L ("display server: " + (Board "pgrep -x WindowServer | head -1"))
L ("carried: launchd domains holding the name (ps eww cannot read env here): " + (Board "echo system=$(launchctl print system 2>/dev/null | grep -c CA_DISABLE_FRAMEBUFFER_COMPRESSION) gui=$(launchctl print gui/501 2>/dev/null | grep -c CA_DISABLE_FRAMEBUFFER_COMPRESSION)"))
L ("restart: " + (Board "killall WindowServer 2>&1 | tail -1; echo killed"))
$waited = 0; $up = $false
while ($waited -lt 420) {
  Start-Sleep -Seconds 20; $waited += 20
  $who = Board "stat -f %Su /dev/console 2>&1 | tail -1"
  if ($who -match "piano") { $up = $true; L ("session: " + $who + " after " + $waited + " s"); break }
}
if (-not $up) { L ("session: no console user in " + $waited + " s, last said " + $who + " - the counters below are the old servers"); exit 1 }
Start-Sleep -Seconds $Settle
if ($Load -gt 0) {
  $mid = Counters
  L ("load start: " + (Term $mid "fallbacks") + " fallbacks, " + (Term $mid "hits") + " hits, presenting for " + $Load + " s")
  [void](Board ("cd /Users/Shared; launchctl asuser 501 sudo -u piano /Users/Shared/piano-frametime --fps 120 --seconds " + $Load + " --load 16 >/tmp/compression-off-ft.txt 2>&1"))
}
$after = Counters
L ("carried after the restart: " + (Board "echo system=$(launchctl print system 2>/dev/null | grep -c CA_DISABLE_FRAMEBUFFER_COMPRESSION) gui=$(launchctl print gui/501 2>/dev/null | grep -c CA_DISABLE_FRAMEBUFFER_COMPRESSION)"))
L ("after: " + $after)
$hits0 = Term $before "hits"; $hits1 = Term $after "hits"; $fmt0 = Term $before "format"; $fmt1 = Term $after "format"
$fb0 = Term $before "fallbacks"; $fb1 = Term $after "fallbacks"
L ("delta: hits " + $hits0 + " -> " + $hits1 + ", format refusals " + $fmt0 + " -> " + $fmt1 + ", fallbacks " + $fb0 + " -> " + $fb1)
if (-not $Revert -and $hits1 -gt $hits0 -and ($fmt1 - $fmt0) -le 2) { L "VERDICT: PASS - the display server now hands out surfaces the DPU can scan out"; exit 0 }
if ($Revert) { L ("VERDICT: reverted, hits " + $hits1); exit 0 }
L "VERDICT: FAIL - the term did not clear; the display server still compresses (or the pref is read nowhere that matters)"
exit 1