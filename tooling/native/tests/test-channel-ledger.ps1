# Does a blind pass say it was blind? resume-and-accept probes the command channel before every step and writes
# logs\<tag>-channel.log; acceptance-summary reads that ledger and turns a table of "missing" into a named blind window, which is
# what 2026-12-04 lacked (thirteen missing rows, one dead listener, and a pass that read as thirteen hardware failures). The two
# files only share a line format, so the contract is pinned end to end rather than by reading either one.
#   powershell -NoProfile -ExecutionPolicy Bypass -File tooling/native/tests/test-channel-ledger.ps1
$ErrorActionPreference = 'Stop'
$D = Join-Path $PSScriptRoot '..\..\..'
Set-Location $D
$resume = [IO.File]::ReadAllText('tooling\native\resume-and-accept.ps1')
if ($resume -notmatch 'function Channel-Probe') { throw 'resume-and-accept no longer probes the channel at all' }
if ($resume -notmatch ('Add-Content -Path ' + [regex]::Escape([char]36 + 'CHLOG'))) { throw 'the probe no longer writes the ledger the summary reads' }
if ($resume -notmatch '(?m)^\s+Channel-Probe \$file') { throw 'the probe must run before every step, not only at the start of the pass' }

function Run-Summary([string[]]$ledger, [string]$out) {
  if ($ledger) { Set-Content -Encoding ascii -Path 'logs\_ledgertest-channel.log' -Value $ledger }
  else { Remove-Item 'logs\_ledgertest-channel.log' -Force -ErrorAction SilentlyContinue }
  if (Test-Path $out) { Remove-Item $out -Force }
  $null = & (Join-Path $env:WINDIR 'System32\WindowsPowerShell\v1.0\powershell.exe') -NoProfile -ExecutionPolicy Bypass -File tooling\native\acceptance-summary.ps1 -Prefix _ledgertest -Out $out 2>&1
  return [IO.File]::ReadAllText($out)
}
try {
  $dead = Run-Summary @('12-04 18:20:01 | refresh-sshd-job | UP | 192.168.31.98',
                        '12-04 18:24:02 | overnight-suite | DOWN | 192.168.31.98 | ssh: connect to host 192.168.31.98 port 2222: Connection refused') 'logs\_ledgertest-a.md'
  $row = ($dead -split "`r?`n" | Where-Object { $_ -like '| command channel during the pass |*' })
  if (-not $row) { throw 'the record lost the channel row entirely' }
  if ($row -notmatch '\| FAIL \|') { throw ('a blind probe must make the row open: ' + $row) }
  if ($row -notmatch '1 of 2 probes blind between 12-04 18:20:01 and 12-04 18:24:02' -and $row -notmatch '1 of 2 probes blind between 12-04 18:24:02') {
    throw ('the row has to count the probes and name the window: ' + $row)
  }
  if ($row -notmatch 'overnight-suite') { throw ('the row has to name the step that was blind: ' + $row) }
  if ($dead -notmatch '\*\*blindness\*\*') { throw 'the record must say that missing rows inside the window were never measured' }

  $alive = Run-Summary @('12-04 19:00:01 | refresh-sshd-job | UP | 192.168.31.98',
                         '12-04 19:04:02 | overnight-suite | UP | 192.168.31.98') 'logs\_ledgertest-b.md'
  $row2 = ($alive -split "`r?`n" | Where-Object { $_ -like '| command channel during the pass |*' })
  if ($row2 -notmatch '\| none \|') { throw ('a pass whose every probe answered is not a failure: ' + $row2) }
  if ($alive -match '\*\*blindness\*\*') { throw 'the blindness note belongs to a pass that lost the channel' }

  $old = Run-Summary @() 'logs\_ledgertest-c.md'
  $row3 = ($old -split "`r?`n" | Where-Object { $_ -like '| command channel during the pass |*' })
  if ($row3 -notmatch '\| missing \|') { throw ('a pass with no ledger and no refusals has to admit it cannot say: ' + $row3) }
  Write-Output 'channel ledger: all checks passed'
} finally {
  Remove-Item 'logs\_ledgertest-channel.log','logs\_ledgertest-a.md','logs\_ledgertest-b.md','logs\_ledgertest-c.md' -Force -ErrorAction SilentlyContinue
}
