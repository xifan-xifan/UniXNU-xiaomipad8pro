# One fullscreen churn while the resident console log is watched, so the driver lines that only appear while animating are read:
# fBehind ("a newer swap was queued behind the one waiting"), the cadence percentiles and the flip-mode line. The newest file in
# logs/usb-console/resident is the running boot; a named one from an earlier boot measures a machine that is not there.
param([string]$Board = "", [int]$SshPort = 2222, [int]$Toggles = 8, [int]$PeriodMs = 2500, [string]$Console = "")
$ErrorActionPreference = "Continue"
$D = Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
$KEY = Join-Path $D "retained\backups\usb-dev-key\dev2"
if (-not $Board) { $Board = ((& (Join-Path $PSScriptRoot "board-address.ps1") 2>$null) | Out-String).Trim() -split " " | Select-Object -First 1 }
if (-not $Console) { $Console = (Get-ChildItem (Join-Path $D "logs\usb-console\resident") -File | Sort-Object LastWriteTime -Descending | Select-Object -First 1).FullName }
if (-not (Test-Path $Console)) { Write-Output ("no console log at " + $Console); exit 1 }
$cf = "/Users/Shared/behindprobe-churn.txt"
$dead = [int](($Toggles * $PeriodMs / 1000.0) + 15)
$len0 = (Get-Item $Console).Length
function Board([string]$c) {
  ((& ssh -n -p $SshPort -i $KEY -o StrictHostKeyChecking=no -o UserKnownHostsFile=$env:TEMP\piano-known-hosts -o BatchMode=yes -o LogLevel=ERROR `
        -o ConnectTimeout=15 -o ServerAliveInterval=5 -o ServerAliveCountMax=3 "root@$Board" $c 2>&1) | ForEach-Object { "$_" }) -join ' '
}
Write-Output ("console " + (Split-Path $Console -Leaf) + " at " + $len0 + " bytes, last write " + (Get-Item $Console).LastWriteTime + "; " + $Toggles + " toggles every " + $PeriodMs + " ms")
[void](Board ("cd /tmp; pkill -f piano-fs-loop 2>/dev/null; sleep 3; rm -f $cf $cf.out; launchctl asuser 501 sudo -u piano sh -c 'cd /Users/Shared && (nohup /Users/Shared/piano-fs-loop -o $cf -w ""file:///Users/Shared/video-overlay-repro.html?pause=2000"" -n $Toggles -p $PeriodMs -d $dead -P </dev/null > $cf.out 2>&1 &)' ; echo started"))
Start-Sleep -Seconds ([int](($Toggles * $PeriodMs / 1000.0) + 8))
$churn = ((Board "cat $cf 2>/dev/null") -join " ")
Write-Output ("churn entered=" + ([regex]::Matches($churn, "entered fullscreen")).Count + " exited=" + ([regex]::Matches($churn, "exited fullscreen")).Count)
$fs = [IO.File]::OpenRead($Console); [void]$fs.Seek($len0, [IO.SeekOrigin]::Begin)
$sr = New-Object IO.StreamReader($fs); $tail = $sr.ReadToEnd(); $sr.Close(); $fs.Close()
($tail -split "`r?`n") | Where-Object { $_ -match "queued behind|cadence \\d+ cpu|cadence \\d+:|flip mode:|cursor:" } | ForEach-Object { Write-Output $_ }
Write-Output "done"
