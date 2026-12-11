# One unattended sleep round on an ESP whose macOS entry carries piano-sleep=1 (docs/power.md S1-S3).
# Two evidence paths in one boot: the kernel's own test cycles (piano-sleep-test / -count) and host-requested
# `pmset sleepnow`, the daily path. Every down/up transition is timed from the host; the console keeps the kernel's
# own lines; a marker on Data is written before each leg and read back after the wake, so a wake that comes home to a
# damaged store is a failure and not a pass. Nothing here needs a key press.
#   tooling/native/sleep-round.ps1 -Marker ul59-s1 [-ExtraSleeps 2] [-KernelWindow 620]
param([Parameter(Mandatory=$true)][string]$Marker,[string]$Board='192.168.31.98',[int]$SshPort=2222,
      [int]$KernelWindow=620,[int]$ExtraSleeps=2,[int]$BackSeconds=240,[int]$CapSeconds=1500,[string]$CapScript='capture-com.ps1')
$ErrorActionPreference='Continue'
$D = Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
$LOG = Join-Path $D ('logs\' + $Marker + '-sleep.log')
$CAP = Join-Path $D ('logs\' + $Marker + '-com5.log')
function L([string]$m){ Add-Content -Path $LOG -Encoding ascii -Value ((Get-Date -Format 'HH:mm:ss') + ' | ' + $m) }
$K = Join-Path $D 'retained\backups\usb-dev-key\dev2'
$KH = Join-Path $D '.tmp-known-hosts'
$SSH = @('-i',$K,'-p',"$SshPort",'-o','StrictHostKeyChecking=no',"-o","UserKnownHostsFile=$KH",'-o','BatchMode=yes','-o','ConnectTimeout=6','-o','ServerAliveInterval=5',"root@$Board")
function SH([string]$c){ return ((& ssh @SSH $c 2>&1 | Out-String).Trim()) }
function Alive(){ if(-not (Test-NetConnection -ComputerName $Board -Port $SshPort -InformationLevel Quiet -WarningAction SilentlyContinue)){ return $false }; return ((SH 'echo PONG') -match 'PONG') }
function SleepState(){ return (SH 'sysctl -n machdep.piano_sleep 2>&1 | head -2') }
function MarkerPut([string]$name,[string]$text){ SH ("mkdir -p /Users/piano/Piano-marks; printf '%s\n' '" + $text + "' > /Users/piano/Piano-marks/" + $name + '; sync; md5 -q /Users/piano/Piano-marks/' + $name) }
function MarkerGet([string]$name){ SH ("sync; md5 -q /Users/piano/Piano-marks/" + $name + ' 2>&1') }
# Watch the board for SECONDS, logging every liveness transition with its timestamp. Returns the transition list.
function Watch([int]$seconds,[string]$why){
  $t = @(); $was = $true; $end = (Get-Date).AddSeconds($seconds)
  while ((Get-Date) -lt $end) {
    $now = Alive
    if ($now -ne $was) { $s = if($now){'up'}else{'down'}; $stamp = (Get-Date -Format 'HH:mm:ss'); L ($why + ': ' + $s + ' at ' + $stamp); $t += ($s + '@' + $stamp); $was = $now }
    Start-Sleep 3
  }
  return $t
}
Set-Location $D
L ("round $Marker board=$Board window=$KernelWindow extra=$ExtraSleeps")
if (-not (Alive)) { L 'FAIL-0 no macOS shell'; exit 1 }
$state = SleepState
L ('piano_sleep before: ' + $state)
if ($state -match '^off') { L 'FAIL-1 piano-sleep is off: this entry does not enable system sleep'; exit 1 }
$boot0 = SH 'sysctl -n kern.boottime'
$cap = $null
if (Test-Path (Join-Path $D ('tooling\native\' + $CapScript))) {
  $cap = Start-Process -WindowStyle Hidden -FilePath 'powershell.exe' -ArgumentList @('-NoProfile','-File',('tooling\native\' + $CapScript),'-OutFile',('logs\' + $Marker + '-com5.log'),'-Seconds',"$CapSeconds") -PassThru
  L ('console capture pid ' + $cap.Id + ' -> ' + $CAP)
}
L 'leg A: the kernel test cycles (piano-sleep-test/-count), watched from the host'
$A = Watch $KernelWindow 'A'
L ('A transitions: ' + (@($A) -join ' '))
$fa = @($A | Where-Object { $_ -like 'down@' }).Count
if ($fa -lt 1) { L 'FAIL-A no test suspend in the window' }
$fail = 0
for ($i = 1; $i -le $ExtraSleeps; $i++) {
  $name = $Marker + "-s$i.txt"; $text = "$name $(Get-Date -Format 'HH:mm:ss') $((Get-Random))"
  $md5 = MarkerPut $name $text
  if ($md5 -notmatch '^[0-9a-f]{32}$') { L "FAIL-B$i marker not written ($md5)"; $fail++; continue }
  L ("B${i}: marker $name md5 $md5, asking for sleep")
  Start-Process -WindowStyle Hidden -FilePath 'ssh.exe' -ArgumentList (@($SSH) + @('pmset sleepnow')) | Out-Null
  $B = Watch $BackSeconds "B$i"
  $down = @($B | Where-Object { $_ -like 'down@' }).Count
  $up = @($B | Where-Object { $_ -like 'up@' }).Count
  if (-not (Alive)) { L "FAIL-B$i no macOS after the request"; exit 3 }
  $after = MarkerGet $name
  $ok = ($after -eq $md5)
  if (-not $ok) { $fail++ }
  L ("B${i}: transitions " + (@($B) -join ' ') + ' down=' + $down + ' up=' + $up + ' marker ' + $(if($ok){'ok'}else{"DAMAGED ($after)"}))
  L ('B' + $i + ': ' + (SleepState))
  Start-Sleep 20
}
L ('console: ' + (@(Select-String -Path $CAP -Pattern 'piano-sleep: suspend' -ErrorAction SilentlyContinue).Count) + ' suspend lines, ' +
   (@(Select-String -Path $CAP -Pattern 'woke after' -ErrorAction SilentlyContinue).Count) + ' woke-after lines, ' +
   (@(Select-String -Path $CAP -Pattern 'IOCPUSleepKernel' -ErrorAction SilentlyContinue).Count) + ' IOCPUSleepKernel lines')
L ('final ' + (SleepState))
$boot1 = SH 'sysctl -n kern.boottime'
if ($boot1 -ne $boot0) { L ("NOTE boottime moved: $boot0 -> $boot1 (the board rebooted instead of waking)"); $fail++ }
if ($fail) { L ("DONE-SLEEP failures=$fail"); exit 2 }
L 'DONE-SLEEP'

