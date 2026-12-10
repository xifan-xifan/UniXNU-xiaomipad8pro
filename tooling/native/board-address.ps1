<#
.SYNOPSIS
Print the tablet's current USB-network address, so a leg can be aimed at it without Wi-Fi.

.DESCRIPTION
The persistent install's Wi-Fi still needs a SET20 from airportd before it joins (docs/drivers/wifi-toggle-rejoin.md), so
for now the way in from this machine is the USB gadget's network function: macOS names it en1, Windows binds it as
"UniXNU piano network", and both ends fall back to a link-local address because neither side has a server. The address is
chosen per boot, so a leg that hard-codes a Wi-Fi lease is blind until the join lands. This asks the root pipe - the path
that survives any network state - for en1's address, then checks the ssh port the legs use.

  tooling/native/board-address.ps1                 # the address and whether ssh answers, or a reason and exit 3/4
  tooling/native/board-address.ps1 -Quiet          # silent; exit 0 only when ssh is reachable at that address
  $b = tooling/native/board-address.ps1 -Address   # just the address, for -Board

Key and port are the pair the rounds already use (retained/backups/usb-dev-key/dev2, port 2222). scp over this link
carried 1 MiB in well under a second on 2026-12-08, so files go this way and not down the root pipe: a host write of a
few hundred bytes there has stopped the pipe for the rest of the boot (tooling/native/win-push-file.py).
#>
[CmdletBinding()]
param([string]$Port = 'COM6', [switch]$Quiet, [switch]$Address)
$ErrorActionPreference = 'Continue'
$root = Split-Path $PSScriptRoot | Split-Path
$cmd = 'ifconfig en1'   # asked bare: while the root union answers ENOENT for every multi-linked name, grep
# cannot exec on the board (docs/results-2026-12-10-every-multi-linked-file-on-the-root-volume-answers-enoent.md),
# and this tool read that silence as no address.
# The handshake piano-console.ps1 and piano-shell.ps1 already make: a resident console capture (capture-com.ps1 -Resident)
# holds the CDC-ACM ports and stands down only while logs\\usb-console\\.busy is there. On 2026-12-08 the ul175 round left one
# running, so this tool got "Access to the path 'COM6' is denied" and returned nothing, and six legs of the acceptance suite
# failed for want of an address while the board was answering that very pipe.
$pause = Join-Path (Join-Path $root 'logs\usb-console') '.busy'
New-Item -ItemType File -Force -Path $pause | Out-Null
$out = ''
try {
  for ($pass = 1; $pass -le 3; $pass++) {
    if ($pass -gt 1) { Start-Sleep -Milliseconds 2500 }   # the resident capture needs a beat to notice the marker
    $out = (& python (Join-Path $PSScriptRoot 'win-user-pipe.py') --port $Port --timeout 40 $cmd 2>&1) -join [char]10
    if ($out -notmatch 'denied|PermissionError') { break }
  }
} finally { Remove-Item $pause -Force -ErrorAction SilentlyContinue }
$m = [regex]::Match($out, 'inet ([0-9]{1,3}(?:\.[0-9]{1,3}){3})')
$addr = $m.Groups[1].Value
if (-not $addr) { if (-not $Quiet -and -not $Address) { 'no address on en1: ' + ($out -replace '\s+', ' ') }; exit 3 }
Set-Content -Path (Join-Path (Split-Path $PSScriptRoot | Split-Path) 'logs\.board-address') -Value $addr -Encoding ascii -ErrorAction SilentlyContinue
$tcp = Test-NetConnection -ComputerName $addr -RemotePort 2222 -InformationLevel Quiet -WarningAction SilentlyContinue
if ($Address) { $addr; exit 0 }
if (-not $Quiet) { $addr + ' ssh2222=' + [int]$tcp }
if (-not $tcp) { exit 4 }
exit 0
