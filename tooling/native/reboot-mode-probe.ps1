# Does a plain software reboot come back on its own? Two reboots from macOS parked in ABL fastboot and needed a host touch
# (fastboot --set-active=a), while the cold-boot rounds - which reboot with `shutdown -r +1` and recover the park themselves -
# call the same thing a pass. This takes the two forms separately and grades each attempt by what answers first: a fastboot
# device (parked) or ssh (back in macOS). Recovery after a park is the documented one, and every attempt is timed.
#   tooling/native/reboot-mode-probe.ps1 [-Mode immediate|graceful] [-Attempts 3]
param([string]$Board = '192.168.31.98', [int]$SshPort = 2222, [string]$Serial = '7ccdd855', [ValidateSet('immediate','graceful')][string]$Mode = 'immediate', [int]$Attempts = 3, [int]$BootSeconds = 540, [int]$WaitUpSeconds = 0)
. (Join-Path $PSScriptRoot 'board-up.ps1')
$ErrorActionPreference = 'Continue'
Set-Location (Join-Path $PSScriptRoot '..\..')
$KEY = 'retained\backups\usb-dev-key\dev2'
$FB = 'out\pt33\platform-tools\fastboot.exe'
$log = "logs\reboot-$Mode-$((Get-Date -Format 'MMdd-HHmmss')).log"
function L([string]$m) { $line = (Get-Date -Format 'HH:mm:ss') + ' | ' + $m; Add-Content -Path $log -Value $line; $line }
function Board([string]$c) {
  ((& ssh -n -p $SshPort -i $KEY -o StrictHostKeyChecking=no -o UserKnownHostsFile=$env:TEMP\piano-known-hosts -o BatchMode=yes -o LogLevel=ERROR `
        -o ConnectTimeout=6 -o ServerAliveInterval=5 -o ServerAliveCountMax=2 "root@$Board" $c 2>&1) | ForEach-Object { "$_" }) -join ' '
}
function Answers { return ((Board $script:UpMarkerAsk) -match $script:UpPattern) }
function Parked { return (((& $FB devices 2>&1) | Out-String) -match [regex]::Escape($Serial)) }
function Settle([int]$limit) {          # ssh answering is not enough: the Aqua session needs a moment more
  $end = (Get-Date).AddSeconds($limit)
  while ((Get-Date) -lt $end) { if (Answers) { Start-Sleep -Seconds 45; if ((Board 'pgrep -x Finder') -match '\d') { return $true } }; Start-Sleep -Seconds 10 }
  return $false
}
L "=== reboot mode $Mode, $Attempts attempts (parked = a fastboot device answers before ssh)"
for ($n = 1; $n -le $Attempts; $n++) {
  if (-not (Settle $BootSeconds)) { L ("attempt $n : the board never came back to macOS before the limit; nothing to reboot"); break }
  # The park happens on some reboots and not others, and the difference so far is how long the board had been up: three parks
  # at 87-106 s of uptime, one clean return at 406 s. piano-boot-guard decides at 180 s, so record the uptime at the moment of
  # the reboot and let -WaitUpSeconds hold the reboot until past the guard.
  $el0 = (Board 'echo $(( $(date +%s) - $(sysctl -n kern.boottime | sed -E "s/.*sec = ([0-9]+).*/\1/)) ))')
  if ($el0 -notmatch '^\d+$') { $el0 = '?' }
  if ($WaitUpSeconds -gt 0 -and [int]$el0 -lt $WaitUpSeconds) {
    L ("  waiting " + ($WaitUpSeconds - [int]$el0) + " s so the board has been up past the guard")
    Start-Sleep -Seconds ($WaitUpSeconds - [int]$el0); $el0 = (Board 'echo $(( $(date +%s) - $(sysctl -n kern.boottime | sed -E "s/.*sec = ([0-9]+).*/\1/)) ))')
  }
  L ("  board uptime at the reboot: " + $el0 + " s")
  L ("attempt $n : macOS up, boot " + ((Board 'sysctl -n kern.boottime') -replace '\s+', ' '))
  $cmd = if ($Mode -eq 'immediate') { '/sbin/shutdown -r now' } else { '/sbin/shutdown -r +1' }
  $t0 = Get-Date
  L ('  issuing ' + $cmd)
  [void](Board $cmd)
  if ($Mode -eq 'graceful') { Start-Sleep -Seconds 75 }
  $verdict = 'timeout'
  while (((Get-Date) - $t0).TotalSeconds -lt $BootSeconds) {
    if (Parked) { $verdict = 'PARKED in ABL fastboot'; break }
    if (Answers) { $verdict = 'back in macOS'; break }
    Start-Sleep -Seconds 5
  }
  $el = [math]::Round(((Get-Date) - $t0).TotalSeconds, 0)
  L ("  verdict: $verdict after $el s")
  if ($verdict -like 'PARKED*') {
    L ('  retry count: ' + (((& $FB -s $Serial getvar slot-retry-count:a 2>&1) | Out-String) -split "`r?`n" | Where-Object { $_ -match ':' } | Select-Object -First 1).Trim())
    L ('  recovering: ' + (((& $FB -s $Serial --set-active=a 2>&1) | Out-String) -replace '\s+', ' '))
    L ('  rebooting: ' + (((& $FB -s $Serial reboot 2>&1) | Out-String) -replace '\s+', ' '))
  }
}
L 'probe done'
