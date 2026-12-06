# Does the re-arm tool refill the retry budget, or only the unbootable bit?
#
# 2026-12-06 18:45: every write round died at maint-session's door with "slot-retry-count:a is 0, so ABL refuses every
# image with Load Error: --set-active=a (metadata only)", because slot-rearm only ran --set-active=a when
# slot-unbootable:a read yes. This board read unbootable no / retry 0 / successful no, so the tool reported a door it
# could not open and left the tablet unbootable. One retry left is the same stall one boot later, so both are covered.
#   powershell -NoProfile -ExecutionPolicy Bypass -File tooling/native/tests/test-slot-rearm-door.ps1
$ErrorActionPreference = 'Stop'
Set-Location (Join-Path $PSScriptRoot '..\..\..')
$sr = [IO.File]::ReadAllText('tooling\native\slot-rearm.ps1')
if (-not $sr.Contains("-match '^[01]$'")) { throw 'the re-arm tool only refills the unbootable bit, so a spent retry budget keeps ABL refusing every image' }
if ($sr -notmatch '--set-active=a') { throw 'the re-arm tool no longer uses the ABL verb that refills the retries' }
$ms = [IO.File]::ReadAllText('tooling\persist\maint-session.py')
if ($ms -notmatch 'slot-retry-count') { throw 'maint-session no longer reads the retry budget it refuses to write behind' }
Write-Output 'slot re-arm door: all checks passed'
