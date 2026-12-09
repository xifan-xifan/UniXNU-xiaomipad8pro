# The Windows end of the maintenance RAM session. The prepared per-unit image (out/persistent/maint/prepared.json)
# gives the tablet 10.80.<b2>.<base+2> and names the host 10.80.<b2>.<base+1>, while Windows puts no address of its own
# on the tablet's USB NCM adapter (it takes an APIPA 169.254 one, which is exactly what the daily macOS line needs).
# So a maintenance session dies at "no maintenance shell" until the host's own /30 exists: two slot-rearm legs on
# 2026-12-09 lost the slot-success write this way. Setting an interface address needs elevation, so -Apply re-runs
# itself through RunAs, and only -Apply writes anything.
#   tooling/native/maint-link-ip.ps1                          read-only: what the host has, what the image expects
#   tooling/native/maint-link-ip.ps1 -Apply                   add the expected address (one elevation prompt)
#   tooling/native/maint-link-ip.ps1 -Apply -Adapter '以太网 4'
# Run it while the maintenance image is booted: with the daily line up the adapter carries the daily gadget MAC, and
# adding a /30 there would take the APIPA address away from the link macOS is being graded on, so that case refuses.
param([switch]$Apply, [switch]$Force, [string]$Adapter = '', [string]$Record = 'out\persistent\maint\prepared.json')
$ErrorActionPreference = 'Stop'
$D = Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
Set-Location $D
if (-not (Test-Path $Record)) { Write-Output ("no " + $Record + " - a maint-boot builds the per-unit image first"); exit 2 }
$rec = Get-Content -Raw $Record | ConvertFrom-Json
$want = $rec.identity.host_ip
$devMac = ($rec.identity.device_mac -replace ':', '-').ToUpper()
Write-Output ("image wants host " + $want + "/30, tablet " + $rec.identity.device_mac + " at " + $rec.identity.device_ip + ", gadget serial " + $rec.identity.gadget_serial)
$cand = @(Get-NetAdapter | Where-Object { $_.Status -eq 'Up' -and ($_.MacAddress -like '02-00-00-00-*' -or $_.InterfaceDescription -match 'UniXNU|piano|NCM|RNDIS') })
if ($Adapter) { $cand = @($cand | Where-Object Name -eq $Adapter) }
if (-not $cand.Count) { Write-Output 'no tablet USB adapter is up - start the maintenance session (maint-boot) and rerun'; exit 3 }
$refused = 0
foreach ($c in $cand) {
  $ips = @(Get-NetIPAddress -InterfaceIndex $c.ifIndex -AddressFamily IPv4 -ErrorAction SilentlyContinue)
  Write-Output ($c.Name + ' [' + $c.InterfaceDescription + '] mac ' + $c.MacAddress + ' has ' + (($ips | ForEach-Object { $_.IPAddress + '/' + $_.PrefixLength }) -join ', '))
  if ($c.MacAddress -ne $devMac -and -not $Force) {
    Write-Output ('  this is not the maintenance gadget (the image says ' + $devMac + '): the daily line is up, so a /30 here would take the APIPA address macOS is being graded on; boot the maintenance image, or pass -Force')
    $refused++
    continue
  }
  if (@($ips | Where-Object IPAddress -eq $want).Count) { Write-Output ('  already carries ' + $want); continue }
  if (-not $Apply) { Write-Output ('  would add ' + $want + '/30 (needs elevation; rerun with -Apply)'); continue }
  $admin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
  if (-not $admin) {
    Start-Process -FilePath (Join-Path $PSHOME 'powershell.exe') -Verb RunAs -ArgumentList @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $PSCommandPath, '-Apply', '-Adapter', $c.Name)
    Write-Output ('  elevation asked for ' + $c.Name + '; rerun without -Apply to read the result')
    continue
  }
  $r = New-NetIPAddress -InterfaceIndex $c.ifIndex -IPAddress $want -PrefixLength 30 -AddressFamily IPv4 -PolicyStore ActiveStore
  Write-Output ('  added ' + $r.IPAddress + '/' + $r.PrefixLength + ' on ' + $c.Name)
}
Write-Output ('reminder: ~/.config/piano/env carries PIANO_MAINT_HOST=' + $rec.identity.device_ip + ' for maint-shell to dial')
if ($refused) { exit 4 }
