# `((Board 'echo UP') -match 'UP')` said a timed-out board was answering, because PowerShell's error record quotes the line
# that failed and that line contains the very word being looked for. The marker now comes from the board's own shell, and this
# grades the rule with the failure text the chains actually meet.
#   powershell -NoProfile -ExecutionPolicy Bypass -File tooling/native/tests/test-board-up.ps1
$ErrorActionPreference = 'Stop'
Set-Location (Join-Path $PSScriptRoot '..\..\..')
. (Join-Path $PSScriptRoot '..\board-up.ps1')
$script:fail = 0
function Check([string]$Name, [bool]$Ok, [string]$Detail) {
  if ($Ok) { Write-Output ('ok   ' + $Name) } else { $script:fail++; Write-Output ('FAIL ' + $Name + ' | ' + $Detail) }
}

Check 'the marker is never spelled in the command we send' ($script:UpMarkerAsk -notmatch 'PONG') $script:UpMarkerAsk

# The ask has to survive the quoting Windows PowerShell 5.1 builds around a native command's arguments, not just the board's
# shell. Measured on the unit on 2026-12-05 with an ask carrying quotes and a backslash: what reached ssh was PO%sn, the board
# printed PONGn, and the write round sat in Wait-Board for nine minutes against a board that had booted and was answering.
$quote = [string][char]34; $slash = [string][char]92
Check 'the ask carries no quote and no backslash' (-not ($script:UpMarkerAsk.Contains($quote) -or $script:UpMarkerAsk.Contains($slash))) $script:UpMarkerAsk
$PS51 = Join-Path $env:WINDIR 'System32\WindowsPowerShell\v1.0\powershell.exe'
if ((Test-Path $PS51) -and (Get-Command python -ErrorAction SilentlyContinue)) {
  $runner = Join-Path $env:TEMP ('piano-ask-argv-' + $PID + '.ps1')
  $src = '. "' + (Join-Path (Get-Location) 'tooling\native\board-up.ps1') + '"' + [Environment]::NewLine +
         'python -c "import sys; sys.stdout.write(sys.argv[1])" $script:UpMarkerAsk' + [Environment]::NewLine
  [IO.File]::WriteAllText($runner, $src)
  $seen = ((& $PS51 -NoProfile -ExecutionPolicy Bypass -File $runner 2>&1) | ForEach-Object { "$_" }) -join ''
  Remove-Item $runner -Force -ErrorAction SilentlyContinue
  Check 'Windows PowerShell hands the board exactly the ask' ($seen -eq $script:UpMarkerAsk) ('5.1 sent [' + $seen + ']')
}

# Verbatim shape of a dead board: ssh's own complaint, then PowerShell quoting the script line that asked for the marker.
$dead = 'ssh : ssh: connect to host 192.168.31.98 port 2222: Connection timed out' + [Environment]::NewLine +
        'At D:\Temp\probe.ps1:3 char:8' + [Environment]::NewLine +
        "+ `$r = ((ssh @SSH 'root@192.168.31.98' $script:UpMarkerAsk 2>&1) | Out-String) -r" + [Environment]::NewLine +
        '    + CategoryInfo          : NotSpecified: (ssh: connect to...ction timed out:String) [], RemoteException'
Check 'a board that timed out is not answering' (-not (Test-UpRead $dead)) 'the failure text read as an answer'
Check 'a board that answers is answering' (Test-UpRead ('PONG' + [Environment]::NewLine)) 'a real answer was refused'
Check 'a marker inside prose is not an answer' (-not (Test-UpRead 'the run printed PONG somewhere in a sentence')) 'prose read as an answer'
Check 'a marker with a stray prefix is not an answer' (-not (Test-UpRead ('echo PONG said the log'))) 'a quoted marker read as an answer'

# Drift: a script may not go back to a word its own failure message repeats. An anchored `^up$` cannot match echoed source,
# so it is the one shape allowed, and it is named rather than silently skipped.
$offenders = @(Get-ChildItem tooling\native\*.ps1 | Where-Object {
  $n = $_.Name
  if ($n -eq 'board-up.ps1' -or $n -eq 'ws-crash-probe.ps1') { return $false }
  $t = Get-Content $_.FullName -Raw
  ($t -match "(?i)-match 'up'") -or ($t -match "(?i)'echo up'")
})
Check 'no script asks the board a word its own error repeats' ($offenders.Count -eq 0) ($offenders.Name -join ', ')

$users = @(Get-ChildItem tooling\native\*.ps1 | Where-Object { (Get-Content $_.FullName -Raw) -match [regex]::Escape('$script:UpMarkerAsk') })
foreach ($u in $users) {
  $t = Get-Content $u.FullName -Raw
  Check ($u.Name + ' loads the shared ask') ($t -match "Join-Path \`$PSScriptRoot 'board-up\.ps1'") 'uses the marker without loading it'
}
Check 'the shared ask is in use' ($users.Count -ge 16) ('only ' + $users.Count + ' file(s) use it')

if ($script:fail) { Write-Output ('FAILURES: ' + $script:fail); exit 1 }
Write-Output ('board-up: all checks passed (' + $users.Count + ' scripts use the shared ask)')
