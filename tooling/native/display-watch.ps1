# What the panel is showing, sampled, so a video stall leaves a timeline instead of a memory.
#
# The owner report of 2026-11-30 22:1x is "Safari fullscreen on bilibili freezes and flicks between a few pictures". Two
# different faults look identical from the couch and only the numbers separate them: the panel keeps scanning a surface the
# compositor stopped updating (INTF counters run, the swap surface ids sit still), or the machine cannot produce frames at
# all (the INTF cadence itself drops and the GPU clocks sit at the floor). The fullscreen switch is read off the swapping
# layer own dimensions - 3200x2136 is the whole panel - so no AppleScript quoting is involved.
#
#   tooling/native/display-watch.ps1 [-Minutes 8] [-Seconds 2] [-Board 192.168.31.98] [-Tag bili]
param([int]$Minutes = 8, [int]$Seconds = 2, [string]$Board = "192.168.31.98", [int]$SshPort = 2222, [string]$Tag = "watch")
$ErrorActionPreference = "Continue"
$D = Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
Set-Location $D
$key = Join-Path $D "retained\backups\usb-dev-key\dev2"
$pf = Join-Path $D "tooling\native\display-watch-probe.sh"
$probe = ((Get-Content -LiteralPath $pf) -join "`n")
$log = Join-Path $D ("logs\display-watch-" + $Tag + "-" + (Get-Date -Format "HHmmss") + ".log")
function Val([string]$t, [string]$re) { return [regex]::Match($t, $re).Groups[1].Value }
function Sample {
  $t0 = Get-Date
  $out = (($probe | & ssh -p $SshPort -i $key -o StrictHostKeyChecking=no -o UserKnownHostsFile=$env:TEMP\piano-known-hosts -o BatchMode=yes -o LogLevel=ERROR -o ConnectTimeout=6 -o ServerAliveInterval=5 -o ServerAliveCountMax=2 "root@$Board" "sh -s" 2>&1) | Out-String)
  return @{ text = ($out -replace "`r", ""); ms = [int]((Get-Date) - $t0).TotalMilliseconds }
}
$prevFrame = 0; $prevStamp = 0; $prevSkip = -1; $prevSurf = ""; $sameStamp = 0
$end = (Get-Date).AddMinutes($Minutes)
"watching " + $Board + " every " + $Seconds + "s for " + $Minutes + " min -> " + $log
while ((Get-Date) -lt $end) {
  $s = Sample
  $t = $s.text
  $stamp = Val $t "at ([0-9]+) us"
  $f1 = Val $t "intf1.*?frame ([0-9]+)"
  $sk = Val $t "skip ([0-9]+)"
  $fl = Val $t "failed ([0-9]+)"
  $layer = Val $t "swap ([0-9]+x[0-9]+)"
  $surf = Val $t "surf=([0-9.]+)"
  $mhz = Val $t "mhz=([0-9]+)"
  $cap = Val $t "cap_mhz=([0-9]+)"
  $hz = "-"; $skipDelta = "-"; $cyc = "?"
  if ($prevStamp -and $stamp -and $prevFrame -and $f1) {
    $dt = [int64]$stamp - [int64]$prevStamp
    if ($dt -gt 0) { $hz = [math]::Round((([int64]$f1 - [int64]$prevFrame) * 1e6) / $dt, 2) } else { $hz = "STAMP-FROZEN" }
  }
  if ($prevSkip -ge 0 -and $sk) { $skipDelta = [int64]$sk - $prevSkip }
  if ($prevSurf -and $surf) { $cyc = $(if ($surf -eq $prevSurf) { "STUCK" } else { "cyc" }) }
  $line = (Get-Date -Format "HH:mm:ss") + " | hz=" + $hz + " frame=" + $f1 + " layer=" + $layer + " surf=" + $surf + " (" + $cyc + ") skip=" + $sk + "+" + $skipDelta + " failed=" + $fl + " gpu=" + $mhz + "/" + $cap + " " + (Val $t "now ([0-9:]+)") + " [" + $s.ms + "ms]"
  Add-Content -LiteralPath $log -Value $line
  Write-Output $line
  if ($stamp) { $prevStamp = $stamp }
  if ($f1) { $prevFrame = $f1 }
  if ($sk) { $prevSkip = [int64]$sk }
  if ($surf) { $prevSurf = $surf }
  Start-Sleep -Seconds $Seconds
}
"done"
