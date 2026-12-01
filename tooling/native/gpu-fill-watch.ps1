# GPU heap fill watch: one row per sample, so a leak shows up as a slope instead of a feeling.
# The BO pool is fixed per boot and the scattered wired BOs outside it are what XNU is asked for per frame, so a row that climbs
# while nothing runs is a leak, and a row that steps when an app opens is sizing. The probe travels base64-encoded so the remote
# shell never sees unbalanced quoting. Rows are appended per sample; read the file, not the console.
#   tooling/native/gpu-fill-watch.ps1 -Minutes 30 -Seconds 20 -Tag fill1
param([int]$Minutes = 30, [int]$Seconds = 20, [string]$Board = "192.168.31.98", [int]$SshPort = 2222, [string]$Tag = "fill")
$ErrorActionPreference = "Continue"
$D = Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
$key = Join-Path $D "retained\backups\usb-dev-key\dev2"
$pf = Join-Path $D "tooling\native\gpu-fill-probe.sh"
$probeText = (Get-Content -LiteralPath $pf) -join "`n"
$b64 = [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes($probeText))
$remote = "echo " + $b64 + " | base64 -d | sh"
$log = Join-Path $D ("logs\gpu-fill-" + $Tag + "-" + (Get-Date -Format "HHmmss") + ".log")
("watching " + $Board + " every " + $Seconds + "s for " + $Minutes + " min -> " + $log) | Out-File -FilePath $log -Encoding utf8
$end = (Get-Date).AddMinutes($Minutes)
while ((Get-Date) -lt $end) {
  $t = ((& ssh -n -p $SshPort -i $key -o StrictHostKeyChecking=no -o UserKnownHostsFile=$env:TEMP\piano-known-hosts -o BatchMode=yes -o LogLevel=ERROR -o ConnectTimeout=5 -o ServerAliveInterval=5 -o ServerAliveCountMax=1 "root@$Board" $remote 2>&1) | Out-String) -replace "`r", ""
  $lines = @($t -split "`n" | ForEach-Object { $_.Trim() } | Where-Object { $_ -ne "" })
  $pool = ""; $bo = ""; $wired = ""; $up = ""; $hot = ""
  foreach ($l in $lines) {
    if ($l -match "^pool=") { $pool = $l }
    elseif ($l -match "^alloc ") { $bo = $l }
    elseif ($l -match "^wired-pages=") { $wired = $l }
    elseif ($l -match "load average") { $up = ($l -replace "\s+", " ").Trim() }
    elseif ($l -match "^[0-9.]+ \S" -and $hot -eq "") { $hot = ($l -replace "\s+", " ").Trim() }
  }
  $row = (Get-Date -Format "HH:mm:ss") + " | " + $pool + " | " + $bo + " | " + $wired + " | " + $up + " | " + $hot
  if ($pool -eq "") { $row = (Get-Date -Format "HH:mm:ss") + " | down: " + (($lines | Select-Object -First 1) -replace "\s+", " ") }
  $row | Out-File -FilePath $log -Append -Encoding utf8
  Start-Sleep -Seconds $Seconds
}
("done " + (Get-Date -Format "HH:mm:ss")) | Out-File -FilePath $log -Append -Encoding utf8

