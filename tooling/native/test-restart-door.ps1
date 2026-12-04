# Host test for the restart door: the command has to be a timed one handed to launchd, must never be the immediate one that
# parks the board, and the label has to survive characters a round name can carry.
. (Join-Path $PSScriptRoot 'restart-door.ps1')
$fails = @()
$c = New-RestartCommand -Tag 'ul120 door/1'
if ($c -notmatch 'launchctl submit -l com\.unixnu\.restart\.ul120-door-1 --') { $fails += ('label from a untidy tag: ' + $c) }
if ($c -notmatch '/sbin/shutdown -r \+1 round-ul120-door-1$') { $fails += ('timed restart: ' + $c) }
if ($c -match '-r now') { $fails += ('the immediate restart came back: ' + $c) }
if ((New-RestartCommand -Tag 'x' -DelayMin 0) -notmatch '/sbin/shutdown -r \+1 ') { $fails += 'a zero delay is not clamped to a minute' }
$seen = ''
$asked = Ask-Restart -Tag 'switch' -Send { param($cmd) $script:seen = $cmd; 'submitted' }
if ($seen -notmatch 'com\.unixnu\.restart\.switch') { $fails += ('the sender never saw the command: [' + $seen + ']') }
if ($asked -ne 'submitted') { $fails += ('the door did not pass the sender answer through: ' + $asked) }
if ((Ask-Restart -Tag 'nobody') -notmatch 'launchctl submit') { $fails += 'without a sender the door should still print the command' }
foreach ($f in 'android-door-chain.ps1', 'device-switch-round.ps1') {
  $t = (Get-Content (Join-Path $PSScriptRoot $f) -Raw)
  if ($t -match 'shutdown -r now') { $fails += ($f + ' still asks for the immediate restart') }
  if ($t -notmatch 'Ask-Restart') { $fails += ($f + ' does not go through the door') }
}
if ($fails.Count) { $fails | ForEach-Object { 'FAIL: ' + $_ }; exit 1 }
'ok: the restart door is a timed launchd job, no round asks for -r now, and both rounds go through the door'
exit 0
