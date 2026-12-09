# Put the ssh listener under supervision on a board whose installed userland predates the fix, and prove the listener
# comes back after it is killed. No reseed and no reflash: both files live on Data, so this survives every boot after it.
#
# Why this exists: the ul102 acceptance pass of 2026-12-04 lost sshd a little after 13:10 while the panel still answered the
# owner, and the summary built at 15:57 (logs/ul102acc-acceptance.md) reports all 13 legs missing with nothing to say why.
# The installed job was kept alive only for an unsuccessful exit, and sshd -D leaves 0 when it is signalled. A suite that
# cannot reach the board grades nothing, so the fix goes on before the legs start and a killed listener has to answer again.
#
#   tooling/native/refresh-sshd-job.ps1                  # install if needed, reload, and prove it by killing the listener
#   tooling/native/refresh-sshd-job.ps1 -CheckOnly       # report what is installed and whether it answers, change nothing
#   tooling/native/refresh-sshd-job.ps1 -NoKill          # install and reload, but do not kill the listener
param([string]$Board = '192.168.31.98', [int]$SshPort = 2222, [string]$Key = 'retained\backups\usb-dev-key\dev2',
      [string]$Tag = 'sshdrefresh', [string]$Log = '', [switch]$CheckOnly, [switch]$NoKill)
$ErrorActionPreference = 'Continue'
$D = Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
Set-Location $D
if (-not $Log) { $Log = 'logs\' + $Tag + '-' + (Get-Date -Format 'MMdd-HHmmss') + '.log' }
if (-not (Test-Path (Split-Path -Parent $Log))) { New-Item -ItemType Directory -Path (Split-Path -Parent $Log) | Out-Null }
function L($m) { $line = ('{0:HH:mm:ss} | {1}' -f (Get-Date), $m); Add-Content -Path $Log -Value $line; Write-Host $line }
function Str($blocks) { ($blocks | ForEach-Object { "$_" }) -join ' ' }
function Board($cmd) {
  Str (& ssh -n -p $SshPort -i $Key -o StrictHostKeyChecking=no -o UserKnownHostsFile=$env:TEMP\piano-known-hosts -o BatchMode=yes -o LogLevel=ERROR `
        -o ConnectTimeout=10 -o ServerAliveInterval=5 -o ServerAliveCountMax=3 "root@$Board" $cmd 2>&1)
}
function Put($src, $dst) {
  Str (& scp -P $SshPort -i $Key -o StrictHostKeyChecking=no -o UserKnownHostsFile=$env:TEMP\piano-known-hosts -o BatchMode=yes -o LogLevel=ERROR `
        -o ConnectTimeout=15 $src "root@${Board}:$dst" 2>&1)
}
function Answering([int]$WaitSeconds) {
  $end = (Get-Date).AddSeconds($WaitSeconds)
  while ((Get-Date) -lt $end) {
    if ((Board 'echo CHANNEL_UP' 2>&1) -match 'CHANNEL_UP') { return $true }
    Start-Sleep -Seconds 3
  }
  return $false
}
$SH = 'tooling\native\piano-sshd\piano-sshd.sh'
$PL = 'tooling\native\piano-sshd\com.unixnu.piano-sshd.plist'
function HashFile([string]$path) { $b = [System.IO.File]::ReadAllBytes($path); ([System.BitConverter]::ToString([System.Security.Cryptography.SHA256]::Create().ComputeHash($b)) -replace '-','').ToLower() }
$wantSh = HashFile $SH
$wantPl = HashFile $PL
L ('refresh sshd on ' + $Board + ':' + $SshPort + ' (script ' + $wantSh.Substring(0, 12) + ', job ' + $wantPl.Substring(0, 12) + ')')
if (-not (Answering 20)) {
  # Saying this plainly is the point: without it every later leg reads as its own failure, which is how 2026-12-04 lost a pass.
  L 'REFUSE: nothing answers ssh, so the command channel is already gone and nothing can be installed - the board has to reboot'
  exit 3
}
$have = (Board 'shasum -a 256 /usr/local/libexec/piano-sshd 2>/dev/null | cut -c1-64; grep -c "<true/>" /Library/LaunchDaemons/com.unixnu.piano-sshd.plist 2>/dev/null') -split "`r?`n"
$haveSh = ($have[0] -replace '\s', '')
if ($haveSh -eq $wantSh -and $have.Count -gt 1 -and $have[1] -match '^\s*[1-9]') {
  L 'the supervised script and the unconditional KeepAlive are already installed'
} else {
  L ('installed script ' + $(if ($haveSh) { $haveSh.Substring(0, [Math]::Min(12, $haveSh.Length)) } else { 'unreadable' }) + ' (we have ' + $wantSh.Substring(0, 12) + ')')
  if ($CheckOnly) { L 'REFUSE: -CheckOnly asked for a report only'; exit 4 }
  $null = Put $SH '/tmp/piano-sshd.new'
  $null = Put $PL '/tmp/com.unixnu.piano-sshd.plist.new'
  $staged = (Board 'shasum -a 256 /tmp/piano-sshd.new /tmp/com.unixnu.piano-sshd.plist.new 2>&1') -join ' '
  if ($staged -notmatch $wantSh -or $staged -notmatch $wantPl) {
    L ('REFUSE: the staged copies are not the two files we sent: ' + $staged)
    exit 5
  }
  L 'staged copies match both hashes'
  $shn = (Board 'sh -n /tmp/piano-sshd.new 2>&1; echo rc=$?')
  if ($shn -notmatch 'rc=0') { L ('REFUSE: the board will not parse the script: ' + $shn); exit 6 }
  $null = Board 'cp /usr/local/libexec/piano-sshd /tmp/piano-sshd.prev 2>/dev/null; install -m 0755 /tmp/piano-sshd.new /usr/local/libexec/piano-sshd && install -m 0644 /tmp/com.unixnu.piano-sshd.plist.new /Library/LaunchDaemons/com.unixnu.piano-sshd.plist && echo INSTALLED'
  $back = (Board 'shasum -a 256 /usr/local/libexec/piano-sshd | cut -c1-64') -replace '\s', ''
  if ($back -ne $wantSh) { L ('REFUSE: after the install the listener script still hashes ' + $back); exit 7 }
  L 'both files are in place and hash back the same'
  if ($CheckOnly) { L '-CheckOnly asked for a report only: files staged and verified, job not reloaded'; exit 0 }
  $reload = (Board 'launchctl bootout system/com.unixnu.piano-sshd 2>/dev/null; launchctl bootstrap system /Library/LaunchDaemons/com.unixnu.piano-sshd.plist 2>&1; echo rc=$?')
  L ('reload: ' + ($reload -replace '\s+', ' '))
}
if (-not (Answering 60)) { L 'FAIL: the listener does not answer after the reload'; exit 8 }
$job = (Board 'launchctl print system/com.unixnu.piano-sshd 2>&1 | grep -E "state =|runs =|last exit code" | head -3') -replace '\s+', ' '
L ('job: ' + $job)
if ($NoKill) { L 'PASS without the kill (asked for with -NoKill): the supervised listener answers'; exit 0 }
# The proof, not a proxy for it: kill the listener and require it back on its own. A clean exit used to be the end of the story.
$before = (Board 'pgrep -f "sshd -D -p 2222" | head -1') -replace '\s', ''
$kill = (Board 'pkill -TERM -f "sshd -D -p 2222" 2>/dev/null; echo killed=$?')
L ('killed the listener (' + ($kill -replace '\s+', ' ') + ', was pid ' + $before + ')')
Start-Sleep -Seconds 6
if (-not (Answering 60)) {
  L 'FAIL: the listener did not come back within 66 s of being signalled - that is exactly the failure this job had'
  exit 9
}
$after = (Board 'pgrep -f "sshd -D -p 2222" | head -1') -replace '\s', ''
$said = (Board 'tail -3 /private/var/log/piano-sshd.log 2>/dev/null') -replace '\s+', ' '
L ('back as pid ' + $after + ' (was ' + $before + '); log says: ' + $said)
if (-not $after -or $after -eq $before) { L 'FAIL: no new listener pid, so the channel answered from a process that was never replaced'; exit 10 }
L 'PASS: the listener answered again on its own after being signalled'
exit 0
