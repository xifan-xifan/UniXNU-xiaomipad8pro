# Read what the Metal frontend's display hold said about itself on the running boot (frontend 0017): every process that
# loaded the plugin leaves /private/tmp/hold-<progname>.txt, one line per note, and a refused open leaves its errno.
#   tooling/native/hold-notes.ps1                     # the directory listing plus any open failures
#   tooling/native/hold-notes.ps1 -Grep WindowServer  # the lines of one process
param([string]$Board='192.168.31.98',[int]$SshPort=2222,[string]$Grep='')
$ErrorActionPreference='Continue'
$D=Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
$KEY=Join-Path $D 'retained\backups\usb-dev-key\dev2'
$KH=Join-Path $env:TEMP 'piano-known-hosts'
$cmds=@('ls -l /private/tmp/hold-*.txt 2>/dev/null | tail -20','ls -l /private/tmp/hold-open-fail-*.txt 2>/dev/null | tail -6')
if($Grep){
  $remote='for f in /private/tmp/hold-*XX*.txt; do echo "== $f"; head -30 "$f"; done'
  $cmds=@($remote.Replace('XX',$Grep))
}
foreach($c in $cmds){
  $b64=[Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes(($c -replace "`r",'')))
  ((& ssh -p $SshPort -i $KEY -o StrictHostKeyChecking=no -o UserKnownHostsFile=$KH -o BatchMode=yes -o LogLevel=ERROR -o ConnectTimeout=8 "root@$Board" ('printf %s '+$b64+' | base64 -D | sh') 2>&1)|Out-String).Trim()
}
