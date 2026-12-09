<#
.SYNOPSIS
Measure what the producer lease's proof costs the pointer, on one boot, without a second flash.

.DESCRIPTION
machdep.piano_adreno_display_lease picks the proof the A830 gives the display for a directly scanned base: 0 drain (the whole ring
empty) and 1 owner (the frame being fetched retired, and the exclusion carried by the VM's unique mapping plus the swap the display
still holds). ul194 measured the drain proof at hits=0 and lease=4075 refusals on a live desktop, so the question is only whether the
other proof lets a base through and what the panel then does with it. Both stages therefore run the same pointer round
(tooling/native/cursor-plane-round.ps1) on the same boot and print the counters that answer it:

  direct hits  - did a base ever get taken
  lease        - the refusals the proof itself caused
  cursor       - the refusals the pointer layer caused, which is the term behind the quiet cursor
  plane moves  - the pointer moving on the panel's own plane instead of as a recomposited panel

  tooling/native/lease-ab.ps1 [-Tag ul196ab] [-Moves 6] [-Steps 16] [-Port COM7] [-Board <addr>]
#>
[CmdletBinding()]
param([string]$Board = '', [int]$SshPort = 2222, [string]$Tag = 'leaseab', [int]$Moves = 6, [int]$Steps = 16,
      [string]$Port = 'COM7')
$ErrorActionPreference = 'Continue'
Set-Location (Join-Path $PSScriptRoot '..\..')
$KEY = 'retained\backups\usb-dev-key\dev2'
$log = "logs\$Tag-lease-ab.log"
function L([string]$m) { $line = (Get-Date -Format 'HH:mm:ss') + ' | ' + $m; Add-Content -Path $log -Value $line; $line }
function Board([string]$c) {
  ((& ssh -n -p $SshPort -i $KEY -o StrictHostKeyChecking=no -o UserKnownHostsFile=$env:TEMP\piano-known-hosts -o BatchMode=yes -o LogLevel=ERROR `
        -o ConnectTimeout=15 -o ServerAliveInterval=5 -o ServerAliveCountMax=3 "root@$Board" $c 2>&1) | ForEach-Object { "$_" }) -join ' '
}
if (-not $Board) { $Board = ((& (Join-Path $PSScriptRoot 'board-address.ps1') 2>$null) | Out-String).Trim() -split ' ' | Select-Object -First 1 }
if (-not $Board) { L 'no board address (tooling/native/board-address.ps1)'; exit 2 }
$probe = (Board 'sysctl -n machdep.piano_adreno_display_lease')
if ($probe -notmatch '^\s*[01]\s*$') {
  L "this kernel has no machdep.piano_adreno_display_lease (answer: $(($probe -replace '\s+',' ').Trim())): the KC predates the two proofs"
  exit 3
}
$before = $probe.Trim()
L "=== lease A/B $Tag on $Board, proof $before at the start"
$rows = @()
foreach ($mode in @(0, 1, 0)) {
  [void](Board "sysctl machdep.piano_adreno_display_lease=$mode")
  $read = (Board 'sysctl -n machdep.piano_adreno_display_lease').Trim()
  if ($read -ne "$mode") { L "stage $mode refused to arm (reads $read): stopping"; break }
  $z0 = (Board 'sysctl -n machdep.piano_dpu_direct_scanout') -replace '\s+', ' '
  $g0 = (Board 'sysctl -n machdep.piano_gpu_busy') -replace '\s+', ' '
  $round = (& (Join-Path $PSScriptRoot 'cursor-plane-round.ps1') -Board $Board -SshPort $SshPort -Tag "$Tag-m$mode" `
            -Moves $Moves -Steps $Steps -Port $Port 2>&1 | Out-String)
  $z1 = (Board 'sysctl -n machdep.piano_dpu_direct_scanout') -replace '\s+', ' '
  $g1 = (Board 'sysctl -n machdep.piano_gpu_busy') -replace '\s+', ' '
  $tm = (Board 'sysctl -n machdep.piano_adreno_display_lease_terms') -replace '\s+', ' '
  $ws = (Board 'ps -Ao pcpu,comm | awk ''/WindowServer/{print $1; exit}''') -replace '\s+', ' '
  $pick = { param($re, $txt) $m = [regex]::Match($txt, $re); if ($m.Success) { [int64]$m.Groups[1].Value } else { -1 } }
  $h0 = & $pick 'hits=(\d+)' $z0;      $h1 = & $pick 'hits=(\d+)' $z1
  $f0 = & $pick 'fallbacks=(\d+)' $z0; $f1 = & $pick 'fallbacks=(\d+)' $z1
  $l0 = & $pick '\blease=(\d+)' $z0;   $l1 = & $pick '\blease=(\d+)' $z1
  $c0 = & $pick '\bcursor=(\d+)' $z0;  $c1 = & $pick '\bcursor=(\d+)' $z1
  $y0 = & $pick 'layout-miss-allocation=(\d+)' $z0; $y1 = & $pick 'layout-miss-allocation=(\d+)' $z1
  $mv = [regex]::Match($round, 'pointer moved (\d+)')
  $fl = [regex]::Match($round, '(\d+) swaps flipped')
  $cp = [regex]::Match($round, '(\d+) copied')
  $row = [pscustomobject]@{ mode = $mode; hits = $h1 - $h0; fallbacks = $f1 - $f0; lease = $l1 - $l0; cursor = $c1 - $c0
                            layout = $y1 - $y0
                            plane_moves = $(if ($mv.Success) { [int]$mv.Groups[1].Value } else { -1 })
                            flipped = $(if ($fl.Success) { [int]$fl.Groups[1].Value } else { -1 })
                            copied = $(if ($cp.Success) { [int]$cp.Groups[1].Value } else { -1 })
                            windowserver = $ws.Trim() }
  $rows += $row
  L ("STAGE proof={0}: hits +{1} fallbacks +{2} lease +{3} cursor +{4}; plane moves {5}, swaps flipped {6}, copied {7}; {8}" -f `
     $row.mode, $row.hits, $row.fallbacks, $row.lease, $row.cursor, $row.plane_moves, $row.flipped, $row.copied, $row.windowserver)
  L ("  before: " + $z0); L ("  after:  " + $z1)
  L ("  gpu before: " + $g0); L ("  gpu after:  " + $g1)
  L ('  lease terms: ' + $tm)
  $round -split "`r?`n" | Where-Object { $_ -match 'VERDICT|after:|flip after:|refusals' } | ForEach-Object { L ('  round | ' + $_.Trim()) }
}
# The two terms sit in series: the base is compressed (comp=2), so a set without native-gop-direct-compression=2 is refused at the
# layout term and the proof is never asked (ul195-daily reads layout-miss-allocation=5157 with lease=0). Say that instead of
# reporting a lease verdict the boot could not have produced.
$verdict = if ($rows.Count -lt 2) { 'INCONCLUSIVE' }
           elseif (($rows | Where-Object { $_.lease -eq 0 -and $_.layout -gt 0 }).Count -ge 2) {
             'SET-GATE - refused at the layout term (comp=2), so the lease proof was never asked: arm native-gop-direct-compression=2' }
           elseif ($rows[1].hits -gt $rows[0].hits) { 'PASS - the owner proof takes a base the drain proof refused' }
           elseif ($rows[1].lease -lt $rows[0].lease) { 'PARTIAL - fewer lease refusals, still no base: the refusal moved to another term' }
           else { 'FAIL - the owner proof changed no refusal' }
L "VERDICT: $verdict"
$rows | Format-Table -AutoSize | Out-String -Width 130 | ForEach-Object { $_ -split "`r?`n" } | ForEach-Object { L ('  ' + $_) }
if ($before -eq '0' -and $rows[-1].mode -ne 0) { [void](Board 'sysctl machdep.piano_adreno_display_lease=0'); L 'restored the drain proof' }
$verdict