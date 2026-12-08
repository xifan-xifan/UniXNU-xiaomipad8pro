# One owner-sized question, answered by counters: when a finger drags on the cover touchpad, how many pointer updates reach the panel
# per second, and how far apart the MCU reports actually land? The display side was measured on 2026-12-08 (930 synthetic relative
# reports, two whole-panel copies, 168 plane moves per 192), so what is left to tell apart is this link and the composition.
#   tooling/native/pointer-lag-probe.ps1                  # 90 one-second samples
#   tooling/native/pointer-lag-probe.ps1 -Seconds 30
param([string]$Board = "", [int]$SshPort = 2222, [int]$Seconds = 90)
$ErrorActionPreference = "Continue"
$D = Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
$KEY = Join-Path $D "retained\backups\usb-dev-key\dev2"
if (-not $Board) { $Board = ((& (Join-Path $PSScriptRoot "board-address.ps1") 2>$null) | Out-String).Trim() -split " " | Select-Object -First 1 }
$Out = Join-Path $D ("logs\pointer-lag-" + (Get-Date -Format "MMdd-HHmmss") + ".log")
# One ssh, one loop on the board. The counters are the drivers own: readCursorStats (machdep.native_gop_cursor) and
# sysctlPointerCadence (machdep.piano_keyboard_pointer, absent until 67617089 is on the board). The heaviest process rides along, so
# an active second says at once whether a compositor is working for it.
$remote = @'
prev=0
prevsw=0
i=0
while [ $i -lt __N__ ]
do
  v=$(sysctl -n machdep.native_gop_cursor 2>/dev/null)
  m=$(echo "$v" | tr " " "\n" | sed -n "s/^moves=//p")
  s=$(echo "$v" | tr " " "\n" | sed -n "s/^swaps=//p")
  pc=$(sysctl -n machdep.piano_keyboard_pointer 2>/dev/null)
  top=$(ps -Aceo pcpu,comm -r | sed -n 2p)
  ws=$(ps -Aceo pcpu,comm | sed -n "/ WindowServer$/p" | head -1)
  echo "$(date +%T) d_mv=$((m-prev)) d_sw=$((s-prevsw)) top:$top ws:$ws cad$(echo "$pc" | tr -s " ")"
  prev=$m
  prevsw=$s
  i=$((i+1))
  sleep 1
done
echo LAST: $v
echo LASTCAD: $pc
'@
$remote = $remote.Replace("__N__", "$Seconds")# The board runs the script through sh, so the file CRLFs of a Windows checkout have to go first: a done with a carriage return on it is
# not the keyword, and sh reports the while loop as an unexpected end of file.
$remote = $remote.Replace("`r`n", "`n")
$b64 = [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes($remote))
Write-Output ("board " + $Board + ": " + $Seconds + " s of counters - drag the cover touchpad for ~20 s")
ssh -i $KEY -p $SshPort -o StrictHostKeyChecking=no -o ConnectTimeout=8 root@$Board ("echo " + $b64 + " | base64 -d | sh") 2>&1 |
  Tee-Object -FilePath $Out | ForEach-Object { if ($_ -match "d_mv=([0-9]+)") { if ([int]$matches[1] -gt 3) { Write-Output $_ } } else { Write-Output $_ } }
$act = (Get-Content $Out | Select-String "d_mv=(\d+)" | ForEach-Object { [int]$_.Matches[0].Groups[1].Value } | Where-Object { $_ -gt 3 })
if ($act) { Write-Output ("active seconds " + $act.Count + ", peak moves/s " + ($act | Measure-Object -Maximum).Maximum + ", total moves " + ($act | Measure-Object -Sum).Sum) } else { Write-Output "no active second: nothing moved during the probe" }
Write-Output ("log: " + $Out)