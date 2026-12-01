# Board pulse: one compact ssh sample per interval, kept on the host, so a stall leaves a timeline behind.
# Both board losses on this install (the 23:35 guard power-off and the 09:52 loss after the second switch to Android) left
# nothing to read afterwards: the USB console goes quiet on a warm boot and the board keeps no host-readable trace of its last
# live moment, so the stall itself stayed unattributed. The pulse costs one ssh round trip per interval and writes one line.
#   tooling/native/board-pulse.ps1 [-Seconds 45] [-Minutes 0] [-Board 192.168.31.98] [-SshPort 2222]
param([int]$Seconds = 45, [int]$Minutes = 0, [string]$Board = '', [int]$SshPort = 2222)
$ErrorActionPreference = 'Continue'
$D = Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
$find = Join-Path $D 'tooling\native\find-tablet.py'
$key = Join-Path $D 'retained\backups\usb-dev-key\dev2'
$log = Join-Path $D 'logs\board-pulse.log'
New-Item -ItemType Directory -Force -Path (Split-Path $log) | Out-Null
$dev = $Board
$probe = (@(
  'g() { sysctl -n "$1" 2>/dev/null | head -1; }',
  'bt=$(sysctl -n kern.boottime 2>/dev/null | sed -E "s/.*sec = ([0-9]+).*/\1/")',
  'echo "boot=$bt guard=$(g machdep.piano_boot_guard) bootflag=$(g machdep.piano_bootflag) gpu=$(g machdep.piano_gpu_state) busy=$(g machdep.piano_gpu_busy) data=$(g machdep.piano_data_io) dpu=$(g machdep.piano_dpu_clean_threads) gop=$(g machdep.native_gop_flip_lossless)"',
  'pmset -g batt 2>/dev/null | head -1',
  'date "+now=%F %T"') -join "`n")
function Sample {
  $t0 = Get-Date
  $out = (($probe | & ssh -p $SshPort -i $key -o StrictHostKeyChecking=no -o UserKnownHostsFile=$env:TEMP\piano-known-hosts -o BatchMode=yes -o LogLevel=ERROR -o ConnectTimeout=6 -o ServerAliveInterval=5 -o ServerAliveCountMax=2 "root@$dev" 'sh -s' 2>&1) | Out-String)
  $bad = ($out -match 'refused|timed out|No route|closed|Could not resolve|reset by peer|broken pipe') -or (-not $out.Trim())
  return @{ ok = (-not $bad); text = ($out -replace '\s+', ' ').Trim(); ms = [int]((Get-Date) - $t0).TotalMilliseconds }
}
function Note([string]$m) { Add-Content -Path $log -Encoding ascii -Value ((Get-Date -Format 'MM-dd HH:mm:ss') + ' | ' + $m) }
function Refresh {
  if ($Board) { return }
  $a = ((& D:\python3\python.exe $find 2>$null) | Out-String).Trim()
  if ($a) { $script:dev = (($a -split "`r?`n")[0]).Trim() }
}
$end = if ($Minutes -gt 0) { (Get-Date).AddMinutes($Minutes) } else { $null }
$fail = 0; $lost = $false; $lastBoot = ''
Note ('=== board pulse start (every ' + $Seconds + 's' + $(if ($Minutes -gt 0) { ', ' + $Minutes + ' min' } else { ', until stopped' }) + ', board ' + $(if ($dev) { $dev } else { 'auto' }) + ')' )
while (-not $end -or (Get-Date) -lt $end) {
  if (-not $dev) { Refresh }
  if (-not $dev) {
    if (-not $lost) { Note 'pulse: no board address (find-tablet.py silent)'; $lost = $true }
    $fail++; Start-Sleep -Seconds ([Math]::Max($Seconds, 20)); continue
  }
  $s = Sample
  if ($s.ok) {
    if ($lost) { Note ('pulse BACK on ' + $dev + ' after ' + $fail + ' silent samples'); $lost = $false }
    $fail = 0
    $boot = ([regex]::Match($s.text, 'boot=(\d+)')).Groups[1].Value
    if ($lastBoot -and $boot -and $boot -ne $lastBoot) { Note ('pulse: kern.boottime moved ' + $lastBoot + ' -> ' + $boot + ' - the board rebooted under the pulse') }
    if ($boot) { $lastBoot = $boot }
    $lines = $s.text -split '(?=now=)'
    Note ('pulse ' + $s.text + ' | ssh=' + $s.ms + 'ms')
  }
  else {
    $fail++
    if (-not $lost) { Note ('pulse LOST on ' + $dev + ' (ssh ' + $s.ms + 'ms): ' + $s.text); $lost = $true }
    elseif (($fail % 20) -eq 0) { Note ('pulse still silent, ' + $fail + ' samples in a row; re-asking for an address') }
    if ($fail -ge 3) { $script:dev = '' }
  }
  Start-Sleep -Seconds $Seconds
}
Note '=== board pulse ended ==='