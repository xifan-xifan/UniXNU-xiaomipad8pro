# Hunt the shutdown that parks the board in ABL fastboot, and capture what launchd was waiting for while it happened.
# Why: an immediate `shutdown -r now` sometimes leaves the tablet in fastboot until a host runs `fastboot --set-active=a`,
# and the cold-boot rounds absorb that recovery, so their PASS hides it. Every stalled shutdown leaves a
# shutdown_stall_*.shutdownStall report (six on 2026-12-03), and the reboot that follows is the one that parks.
# The stream runs on the board, because a host-side `log stream` over ssh delivers nothing when the board dies mid-write.
#   tooling/native/park-hunt.ps1 [-Tries 5]
param([string]$Board = '192.168.31.98', [int]$SshPort = 2222, [string]$Serial = '7ccdd855', [int]$Tries = 5, [int]$SettleLimit = 540)
. (Join-Path $PSScriptRoot 'board-up.ps1')
$ErrorActionPreference = 'Continue'
Set-Location (Join-Path $PSScriptRoot '..\..')
$KEY = 'retained\backups\usb-dev-key\dev2'
$FB = 'out\pt33\platform-tools\fastboot.exe'
$log = "logs\park-hunt-$((Get-Date -Format 'MMdd-HHmmss')).log"
function L([string]$m) { $line = (Get-Date -Format 'HH:mm:ss') + ' | ' + $m; Add-Content -Path $log -Value $line; $line }
function Board([string]$c) {
  ((& ssh -n -p $SshPort -i $KEY -o StrictHostKeyChecking=no -o UserKnownHostsFile=$env:TEMP\piano-known-hosts -o BatchMode=yes -o LogLevel=ERROR `
        -o ConnectTimeout=6 -o ServerAliveInterval=5 -o ServerAliveCountMax=2 "root@$Board" $c 2>&1) | ForEach-Object { "$_" }) -join ' '
}
function Answers { return ((Board $script:UpMarkerAsk) -match $script:UpPattern) }
function Parked { return (((& $FB devices 2>&1) | Out-String) -match [regex]::Escape($Serial)) }
$stream = 'nohup log stream --style compact --predicate ''process == "launchd" OR eventMessage CONTAINS[c] "shutdown" OR eventMessage CONTAINS[c] "unmount" OR eventMessage CONTAINS[c] "syncing"'' >>/Users/Shared/park-hunt.log 2>&1 & echo STARTED'
L "=== park hunt: up to $Tries immediate reboots, stream on the board, stop at the first park"
for ($n = 1; $n -le $Tries; $n++) {
  $end = (Get-Date).AddSeconds($SettleLimit)
  while ((Get-Date) -lt $end -and -not (Answers)) { Start-Sleep -Seconds 15 }
  if (-not (Answers)) { L "attempt $n : no ssh within the limit, stopping"; break }
  Start-Sleep -Seconds 30
  L ("attempt $n stream: " + ((Board $stream) -replace '\s+', ' '))
  Start-Sleep -Seconds 8
  L ('  uptime before reboot: ' + ((Board 'uptime') -replace '\s+', ' '))
  L ('  issuing shutdown -r now: ' + ((Board '/sbin/shutdown -r now') -replace '\s+', ' '))
  $t0 = Get-Date; $verdict = 'timeout'
  while (((Get-Date) - $t0).TotalSeconds -lt 300) {
    if (Parked) { $verdict = 'PARKED'; break }
    if (Answers) { $verdict = 'back in macOS'; break }
    Start-Sleep -Seconds 5
  }
  L ('  verdict: ' + $verdict + ' after ' + [math]::Round(((Get-Date) - $t0).TotalSeconds, 0) + ' s')
  if ($verdict -eq 'PARKED') {
    Start-Sleep -Seconds 5
    L ('  recovering: ' + ((((& $FB -s $Serial --set-active=a 2>&1) | Out-String) -split "`r?`n" | Select-Object -First 1).Trim()))
    L ('  rebooting: ' + ((((& $FB -s $Serial reboot 2>&1) | Out-String) -split "`r?`n" | Select-Object -First 1).Trim()))
    $end = (Get-Date).AddSeconds($SettleLimit)
    while ((Get-Date) -lt $end -and -not (Answers)) { Start-Sleep -Seconds 15 }
    L ('  stall reports: ' + ((Board 'ls -t /Library/Logs/DiagnosticReports | grep -i shutdownStall | head -3') -replace '\s+', ' '))
    & scp -P $SshPort -i $KEY -o StrictHostKeyChecking=no -o UserKnownHostsFile=$env:TEMP\piano-known-hosts -o BatchMode=yes -o LogLevel=ERROR -o ConnectTimeout=15 ("root@" + $Board + ":/Users/Shared/park-hunt.log") ("logs\park-hunt-" + $n + "-stream.log") 2>&1 | Out-Null
    L ('  stream copied: ' + ((Get-Item ("logs\park-hunt-" + $n + "-stream.log") -ErrorAction SilentlyContinue).Length) + ' bytes')
    break
  }
}
L 'park hunt done'
