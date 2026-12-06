# Can a leg that was never invoked still show up as an evidence row? The flip A/B has reported
# "missing ... only 0 did" in every acceptance round from ul102 to ul137 for two harness reasons:
# tooling/native/daily-checks.ps1 read the arm's verdict from 'logs' + $fTag (a file in the working
# directory, not in logs\), and one edit split the invocation itself across two lines ("& tooling" /
# "ative\control-on-panel-check.ps1"), so neither arm ever ran. Both read as absent evidence instead
# of a broken harness, which is the failure this pins.
#   powershell -NoProfile -ExecutionPolicy Bypass -File tooling/native/tests/test-leg-paths.ps1
$ErrorActionPreference = 'Stop'
Set-Location (Join-Path $PSScriptRoot '..\..\..')
$dc = [IO.File]::ReadAllText('tooling\native\daily-checks.ps1')
$cop = [IO.File]::ReadAllText('tooling\native\control-on-panel-check.ps1')
$read = "'logs\' + `$fTag + '-ctlpanel.log'"
if (-not $dc.Contains($read)) { throw 'the daily leg reads the flip verdict from a path that logs\ is not part of' }
$write = '$log = "logs\$Tag-ctlpanel.log"'
if (-not $cop.Contains($write)) { throw 'the board leg no longer writes its log under logs\, so the arm has nothing to read' }
if ($dc.Contains('& tooling' + [char]10 + 'ative')) { throw 'a leg is invoked through a path split across two lines' }
$split = @(Get-ChildItem tooling\native -Filter *.ps1 | Where-Object { [regex]::IsMatch([IO.File]::ReadAllText($_.FullName), '(?m)^ *& tooling\r?$') })
if ($split.Count) { throw ('invocation split across lines in ' + (($split | ForEach-Object { $_.Name }) -join ', ')) }

$gpu = [IO.File]::ReadAllText('tooling\native\gpu-device-probe.ps1')
if ($gpu -notmatch 'function BoardRaw') { throw 'the device probe has no line-preserving call, so its own output is one line' }
if (-not $gpu.Contains([char]36 + 'out = BoardRaw ')) { throw 'the device probe joins the tool output with spaces again, which hides the verdict and the device list' }

$splitopt = @(Get-ChildItem tooling\native -Filter *.ps1 | Where-Object { [IO.File]::ReadAllText($_.FullName).Contains('UserKnownHostsFile=(') })
if ($splitopt.Count) { throw ('an scp option argument is built with a parenthesised expression, which PowerShell passes as three arguments: ' + (($splitopt | ForEach-Object { $_.Name }) -join ', ')) }
# The same family bites a remote leg: `SH 'text' + $n + ' more'` is argument mode, not an expression,
# so the function binds only the first quoted chunk and the rest is passed as separate arguments. On
# ink-host-check.ps1 that silently cut the settle sleep, and the panel was shot before the app had
# drawn - which reads as "our probe is invisible" instead of "the leg never waited".
$argmode = @(Get-ChildItem tooling\native -Filter *.ps1 | Where-Object {
  [regex]::IsMatch([IO.File]::ReadAllText($_.FullName), "(?m)\b(?:SH|Board|BoardRaw|Str) '(?:[^']|'')+'\s*\+") })
if ($argmode.Count) { throw ('a leg concatenates onto a bare quoted argument, which PowerShell passes as separate arguments: ' + (($argmode | ForEach-Object { $_.Name }) -join ', ')) }

Write-Output 'leg paths: all checks passed'
