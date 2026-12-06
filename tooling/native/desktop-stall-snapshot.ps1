# One-shot capture of the frame path while the desktop looks stuck, so a symptom the owner reports by eye becomes a file:
# the kernel counters plus a burst of DPU frames. Repeating hashes in a fixed order are the frame loop; one hash is a still picture.
#   .\tooling\native\desktop-stall-snapshot.ps1 -Tag safari-flicker
# gop-shot reads the panel scanout, so this needs no GUI session and no Apple event; nothing on the tablet is modified.
param([string]$Board = "192.168.31.98", [int]$SshPort = 2222, [string]$Tag = "stall", [int]$Frames = 8, [int]$DelayDs = 3)
$ErrorActionPreference = "Continue"
$D = Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
$key = Join-Path $D "retained\backups\usb-dev-key\dev2"
$stamp = Get-Date -Format "MMdd-HHmmss"
$out = Join-Path $D "logs\stall\$Tag-$stamp"
New-Item -ItemType Directory -Force -Path $out | Out-Null
function SshRemote([string]$cmd) {
    (& ssh -n -p $SshPort -i $key -o StrictHostKeyChecking=no -o UserKnownHostsFile=$env:TEMP\piano-known-hosts -o BatchMode=yes -o LogLevel=ERROR -o ConnectTimeout=20 "root@$Board" $cmd 2>&1) -join " "
}
$probe = (Get-Content (Join-Path $PSScriptRoot "stall-snapshot-probe.sh") -Raw).Replace([char]13, [char]10)
$tmp = Join-Path $env:TEMP "stall-probe.sh"
[IO.File]::WriteAllText($tmp, $probe)
Get-Content $tmp -Raw | & ssh -p $SshPort -i $key -o StrictHostKeyChecking=no -o UserKnownHostsFile=$env:TEMP\piano-known-hosts -o BatchMode=yes -o LogLevel=ERROR -o ConnectTimeout=20 "root@$Board" "sh -s" 2>&1 | Set-Content (Join-Path $out "probe.txt")
SshRemote "cd /Users/Shared && rm -f f-*.png frames.tgz" | Out-Null
$loop = "cd /Users/Shared; i=1; while [ `$i -le $Frames ]; do /bin/rm -f f-`$i.png; /usr/local/bin/gop-shot /Users/Shared/f-`$i.png >/dev/null 2>&1; sleep 0.$DelayDs; i=`$((`$i+1)); done; ls /Users/Shared/f-*.png 2>/dev/null | wc -l"
Write-Output ("frames: " + (SshRemote $loop))
SshRemote "cd /Users/Shared && tar czf frames.tgz f-*.png 2>/dev/null" | Out-Null
& scp -P $SshPort -i $key -o StrictHostKeyChecking=no -o UserKnownHostsFile=$env:TEMP\piano-known-hosts -o BatchMode=yes -o LogLevel=ERROR "root@${Board}:/Users/Shared/frames.tgz" (Join-Path $out "frames.tgz") 2>&1 | Out-Null
SshRemote "cd /Users/Shared && rm -f f-*.png frames.tgz" | Out-Null
$tgz = Join-Path $out "frames.tgz"
if ((Get-Item $tgz -ErrorAction SilentlyContinue).Length -lt 1000) { Write-Output "no frames pulled"; exit 1 }
tar -xzf $tgz -C $out; Remove-Item $tgz
$shots = Get-ChildItem $out -Filter "f-*.png" | Sort-Object Name
$seen = [ordered]@{}; $seq = @()
foreach ($s in $shots) { $h = (Get-FileHash $s.FullName -Algorithm MD5).Hash.Substring(0, 8); $seq += $h; if (-not $seen.Contains($h)) { $seen[$h] = 0 }; $seen[$h] = $seen[$h] + 1 }
Write-Output ("distinct: " + $seen.Count + " of " + $shots.Count)
Write-Output ("order: " + ($seq -join " "))
$seen.GetEnumerator() | Sort-Object Value -Descending | ForEach-Object { Write-Output ("  " + $_.Value + "x " + $_.Key) }
Set-Content -Path (Join-Path $out "summary.txt") -Value (@("order: " + ($seq -join " ")) + ($seen.GetEnumerator() | ForEach-Object { "  $($_.Value)x $($_.Key)" }))
Write-Output ("saved: " + $out)
