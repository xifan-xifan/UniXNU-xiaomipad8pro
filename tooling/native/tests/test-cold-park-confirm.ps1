# Does a cold-boot round prove a park before it ends the leg on one console reading?
#
# ul175acc-cold1 (2026-12-08 10:50:45) asked launchd for a detached restart, read "reboot: pid 1 launchd opt 0" with no
# handler line, wrote "### round ... PARK" and exited 3 - and the board was back in macOS eleven seconds later with its
# marker intact, so the console had simply not carried the reset. A park that ends the leg is a claim about the board,
# not about one line of text, so the round has to give the reset a window it cannot fit in and lift the verdict when the
# console says otherwise.
#   powershell -NoProfile -ExecutionPolicy Bypass -File tooling/native/tests/test-cold-park-confirm.ps1
$ErrorActionPreference = 'Stop'
Set-Location (Join-Path $PSScriptRoot '..\..\..')
$cb = [IO.File]::ReadAllText('tooling\native\cold-boot-round.ps1')
$i = $cb.IndexOf("if(`$rv.State -eq 'PARK'){")
if ($i -lt 0) { throw 'the round no longer grades a park' }
$pre = $cb.Substring(0, $i)
if ($pre -notmatch 'Start-Sleep -Seconds 90') { throw 'a park ends the leg on a single sample, so a restart the console missed still costs the round' }
if ($pre -notmatch 'rv2\.State -ne .PARK') { throw 'a second reading that is no longer a park does not lift the verdict' }
if ($pre -notmatch 'parkLines2 -gt \$parkLines') { throw 'console lines arriving after the opt-0 line do not lift the verdict' }
if ($cb.IndexOf('### round $Name PARK') -lt $i) { throw 'the park record is written before the confirmation' }
Write-Output 'cold park confirm: all checks passed'