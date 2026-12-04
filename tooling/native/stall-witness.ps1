# Catch a stalled shutdown with a witness running on the board, so the 60 s can be read back afterwards.
# Why: launchd's own stall report is one 1 s sample taken while spindump runs, so it names who was still alive
# and not who was stuck; and a host-side `log stream` over ssh delivers nothing when the board dies mid-write.
# The witness (tooling/native/shutdown-witness.sh) samples WindowServer every 2 s while armed, into the Data
# store, which survives the reset. A new shutdown_stall report after a try is the signal that this reboot stalled.
#   tooling/native/stall-witness.ps1 [-Tries 4]
param([string]$Board = '192.168.31.98', [int]$SshPort = 2222, [string]$Serial = '7ccdd855', [int]$Tries = 4, [int]$SettleLimit = 540)
. (Join-Path $PSScriptRoot 'board-up.ps1')
$ErrorActionPreference = 'Continue'
Set-Location (Join-Path $PSScriptRoot '..\..')
$KEY = 'retained\backups\usb-dev-key\dev2'
$FB = 'out\pt33\platform-tools\fastboot.exe'
$SSH = @('-n','-p',"$SshPort",'-i',$KEY,'-o','StrictHostKeyChecking=no',('-oUserKnownHostsFile=' + $env:TEMP + '\piano-known-hosts'),'-o','BatchMode=yes','-o','LogLevel=ERROR','-o','ConnectTimeout=8','-o','ServerAliveInterval=5','-o','ServerAliveCountMax=2')
$log = 'logs\stall-witness-' + (Get-Date -Format 'MMdd-HHmmss') + '.log'
function L([string]$m) { $line = (Get-Date -Format 'HH:mm:ss') + ' | ' + $m; Add-Content -Path $log -Value $line; $line }
function Board([string]$c) { ((& ssh @SSH ('root@' + $Board) $c 2>&1) | ForEach-Object { "$_" }) -join ' ' }
function Answers { return ((Board $script:UpMarkerAsk) -match $script:UpPattern) }
function Parked { return (((& $FB devices 2>&1) | Out-String) -match [regex]::Escape($Serial)) }
function Stalls { return (Board 'ls /Library/Logs/DiagnosticReports | grep -c shutdownStall').Trim() }
function Wait-Back([string]$what) {
  $end = (Get-Date).AddSeconds($SettleLimit)
  while ((Get-Date) -lt $end) {
    if (Answers) { return 'macos' }
    if (Parked) { return 'parked' }
    Start-Sleep -Seconds 10
  }
  return 'silent'
}
L "=== stall witness: up to $Tries immediate reboots, stopping at the first one that stalls"
$put = @('tooling/native/shutdown-witness.sh', 'tooling/native/com.unixnu.shutdown-witness.plist')
foreach ($f in $put) { & scp -P $SshPort -i $KEY -o StrictHostKeyChecking=no -o UserKnownHostsFile=$env:TEMP\piano-known-hosts -o BatchMode=yes -o LogLevel=ERROR $f ('root@' + $Board + ':/Users/Shared/') 2>&1 | Out-Null }
L ('installed: ' + (Board 'chmod 755 /Users/Shared/shutdown-witness.sh; mkdir -p /Users/Shared/witness; cp /Users/Shared/com.unixnu.shutdown-witness.plist /Library/LaunchDaemons/ 2>&1; launchctl bootstrap system /Library/LaunchDaemons/com.unixnu.shutdown-witness.plist 2>&1 || launchctl kickstart -k system/com.unixnu.shutdown-witness 2>&1; launchctl print system/com.unixnu.shutdown-witness 2>&1 | head -3'))
for ($n = 1; $n -le $Tries; $n++) {
  if (-not (Answers)) { L "try $n : no ssh, waiting"; if ((Wait-Back 'up') -ne 'macos') { L "try $n : board not reachable, stopping"; break } }
  Start-Sleep -Seconds 20
  $pre = (Board 'wc -c < /Users/Shared/witness.log 2>/dev/null || echo 0').Trim()
  $s0 = Stalls
  L ('try ' + $n + ': stalls=' + $s0 + ', witness at ' + $pre + ' bytes, arming ' + (Board 'echo 0 > /Users/Shared/witness/n; : > /Users/Shared/witness/arm'))
  L ('  ' + (Board '/sbin/shutdown -r now') -replace '\s+', ' ')
  $back = Wait-Back 'after'
  L ('  came back as: ' + $back)
  if ($back -eq 'parked') {
    L ('  rescue: ' + ((((& $FB -s $Serial --set-active=a 2>&1) | Out-String) -split "`r?`n" | Where-Object { $_.Trim() } | Select-Object -First 1).Trim()))
    & $FB -s $Serial reboot 2>&1 | Out-Null
    $back = Wait-Back 'rescued'
    L ('  after the rescue: ' + $back)
  }
  if ($back -ne 'macos') { L "try $n : cannot read the witness, stopping"; break }
  $s1 = Stalls
  $post = (Board 'wc -c < /Users/Shared/witness.log 2>/dev/null || echo 0').Trim()
  L ('  stalls after: ' + $s1 + ', witness now ' + $post + ' bytes')
  $out = 'logs\stall-witness-' + $n + '-board.log'
  & ssh @SSH ('root@' + $Board) ('tail -c +' + $pre + ' /Users/Shared/witness.log 2>/dev/null') > $out 2>$null
  L ('  witness chunk: ' + ((Get-Item $out -ErrorAction SilentlyContinue).Length) + ' bytes -> ' + $out)
  if ([int]$s1 -gt [int]$s0) { L 'this reboot stalled: the chunk above holds it'; break }
}
L 'stall witness done'
