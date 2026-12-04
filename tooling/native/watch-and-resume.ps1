# Keep a resumed acceptance pass waiting for the tablet for as long as the tablet needs, without a second command from anyone.
#
# resume-and-accept.ps1 waits -WaitMinutes (6 h by default) for the board to answer and then exits 5 with nothing flashed. A parked
# restart only lets go when the owner finds the tablet and holds the power key, and that can be later than any budget picked in the
# night: on 2026-12-04 the chain had to be re-launched by hand four times (logs\ul97failover-resume.log headers at 05:14, 05:20,
# 05:21, 05:49, 05:50, 06:24). This wrapper is the missing outer loop: it runs the resume pass, and when that pass ends because the
# board never answered it starts another one, so whenever the key gets pressed the acceptance pass begins on its own.
#
# Only exit 5 (the board stayed unreachable) is retried. Any other exit means the pass reached the tablet and something there needs
# reading - esp-write-round, the slot re-arm, a restart round - and repeating that blind would spend A/B retries and rewrite boot_a
# against a board whose state nobody has read. The board's own state is therefore never assumed: every attempt re-derives it.
#   tooling/native/watch-and-resume.ps1 -Tag ul97failover -ESP ul97-failover.img -Expect 8a398af6...
param([Parameter(Mandatory=$true)][string]$Tag,[Parameter(Mandatory=$true)][string]$ESP,[Parameter(Mandatory=$true)][string]$Expect,
      [ValidateSet('all','colds','switches','hard','none')][string]$Legs = 'all',[int]$Attempts = 12,[int]$RetryMinutes = 20,
      [int]$WaitMinutes = 300,[switch]$SkipReArm,[switch]$SkipFlash)
$ErrorActionPreference = 'Continue'
$D = Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
Set-Location $D
# Inherit the module path the machine actually has. A wrapper started from a packaged pwsh brings a PSModulePath that the
# desktop shell cannot resolve (it carried a newline and a path with spaces on 2026-12-05 03:36), and then Get-FileHash is
# simply missing inside refresh-sshd-job.ps1 - which read as "the command channel is not sound" on a board that was answering.
$machineModules = [Environment]::GetEnvironmentVariable('PSModulePath', 'Machine')
$userModules = [Environment]::GetEnvironmentVariable('PSModulePath', 'User')
if ($machineModules) { $env:PSModulePath = @($machineModules, $userModules | Where-Object { $_ }) -join [IO.Path]::PathSeparator }
$PS = 'C:\WINDOWS\System32\WindowsPowerShell\v1.0\powershell.exe'
$LOG = 'logs\' + $Tag + '-watch.log'
function L([string]$m) { $line = (Get-Date -Format 'MM-dd HH:mm:ss') + ' | ' + $m; Add-Content -Path $LOG -Encoding ascii -Value $line; Write-Host $line }
$childArgs = @('-NoProfile','-ExecutionPolicy','Bypass','-File','tooling\native\resume-and-accept.ps1','-Tag',$Tag,'-ESP',$ESP,'-Expect',$Expect,'-Legs',$Legs,'-WaitMinutes',[string]$WaitMinutes)
if ($SkipReArm) { $childArgs += '-SkipReArm' }
if ($SkipFlash) { $childArgs += '-SkipFlash' }
L ('=== watch ' + $Tag + ': up to ' + $Attempts + ' resume passes, each waiting ' + $WaitMinutes + ' min, ' + $RetryMinutes + ' min apart (ESP ' + $ESP + ')')
for ($n = 1; $n -le $Attempts; $n++) {
  $t0 = Get-Date
  $p = Start-Process $PS -ArgumentList $childArgs -WindowStyle Hidden -PassThru
  L ('attempt ' + $n + ' of ' + $Attempts + ': resume pass PID ' + $p.Id + ' (logs\' + $Tag + '-resume.log)')
  $p.WaitForExit()
  $rc = $p.ExitCode
  $mins = [int](((Get-Date) - $t0).TotalMinutes)
  if ($rc -eq 0) {
    # Exit 0 says every leg ran and the table was built, not that every row passed: the pass prints the table and quotes the OPEN rows itself.
    L ('attempt ' + $n + ': every leg ran in ' + $mins + ' min, table at logs\' + $Tag + '-acceptance.md (read its OPEN lines before calling anything a pass)')
    Get-Content ('logs\' + $Tag + '-resume.log') -Tail 6 | ForEach-Object { L ('  ' + $_) }
    exit 0
  }
  if ($rc -ne 5) { L ('attempt ' + $n + ': exit ' + $rc + ' after ' + $mins + ' min. The pass reached the tablet and stopped for a reason that needs reading, so nothing is repeated here; the raw tail is below'); Get-Content $LOG -Tail 1 | Out-Null; Get-Content ('logs\' + $Tag + '-resume.log') -Tail 12 | ForEach-Object { L ('  ' + $_) }; exit $rc }
  L ('attempt ' + $n + ': nothing answered within the wait (exit 5), the board is still held; back to waiting in ' + $RetryMinutes + ' min')
  Start-Sleep -Seconds ([int]($RetryMinutes * 60))
}
L ('watch over: ' + $Attempts + ' passes and none of them reached the tablet. The tablet has to be power-cycled by hand, and 0080 (out/persistent/ul98-haltwatch.img) is the set that removes this dependency at its next restart round'); exit 5