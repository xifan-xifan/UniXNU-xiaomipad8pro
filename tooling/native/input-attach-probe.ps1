# Which input device is actually delivering reports? One ssh, a loop on the board, the drivers own counters per sample:
# the cover MCU pointer (machdep.piano_keyboard_pointer), the panel touch (machdep.piano_touch_native / _mt) and the DPU cursor
# plane (machdep.native_gop_cursor moves). Start it, then touch the screen and drag the cover touchpad inside the window.
param([string]$Board = "", [int]$SshPort = 2222, [int]$Seconds = 120, [int]$EverySeconds = 3)
$ErrorActionPreference = "Continue"
$D = Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
$KEY = Join-Path $D "retained\backups\usb-dev-key\dev2"
if (-not $Board) { $Board = ((& (Join-Path $PSScriptRoot "board-address.ps1") 2>$null) | Out-String).Trim() -split " " | Select-Object -First 1 }
$Out = Join-Path $D ("logs\input-attach-" + (Get-Date -Format "MMdd-HHmmss") + ".log")
$remote = '#!/bin/sh','i=0','while [ $i -lt __N__ ]','do','  k=$(sysctl -n machdep.piano_keyboard_pointer 2>/dev/null | sed -e "s/ gaps.*//")','  tn=$(sysctl -n machdep.piano_touch_native 2>/dev/null | tr " " "\n" | sed -n -e "s/^reports=//p" -e "s/^downs=//p" -e "s/^pointer=//p" | tr "\n" "/")','  tm=$(sysctl -n machdep.piano_touch_mt 2>/dev/null | tr " " "\n" | sed -n -e "s/^frames=//p" -e "s/^pointer=//p" | tr "\n" "/")','  c=$(sysctl -n machdep.native_gop_cursor 2>/dev/null | tr " " "\n" | sed -n -e "s/^moves=//p" -e "s/^shown=//p" | tr "\n" "/")','  echo "$(date +%T) cover[$k] touch_native[$tn] touch_mt[$tm] cursor[$c]"','  i=$((i+1))','sleep __E__','done','echo FINAL' -join [char]10
$loop = [int]($Seconds / $EverySeconds)
$remote = $remote.Replace("__N__", "$loop").Replace("__E__", "$EverySeconds")
$b64 = [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes($remote))
Write-Output ("board " + $Board + ": " + $Seconds + " s - touch the screen for ~10 s, then drag the cover touchpad for ~10 s")
ssh -i $KEY -p $SshPort -o StrictHostKeyChecking=no -o ConnectTimeout=8 root@$Board ("echo " + $b64 + " | base64 -d | sh") 2>&1 | Tee-Object -FilePath $Out
Write-Output ("log: " + $Out)
