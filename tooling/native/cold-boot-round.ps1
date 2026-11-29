# One unattended cold-boot round on the installed daily set: marker, reboot, own console capture, read-back.
#   tooling/native/cold-boot-round.ps1 -Marker ul14-cold2 -Mode shutdown -Name ul14-cold2
# Modes: shutdown (ssh /sbin/shutdown -r +1), console (COM5 line 'reset'), abl (COM5 'reset fastboot', then fastboot reboot).
# Nothing here waits for a person: the console trigger needs COM5 free, so it fires before the capture opens the ports.
param([Parameter(Mandatory=$true)][string]$Marker,[Parameter(Mandatory=$true)][string]$Name,
      [ValidateSet('shutdown','console','abl')][string]$Mode='shutdown',[int]$CaptureSeconds=900,
      [string]$Port='COM5',[string]$Serial='7ccdd855')
$ErrorActionPreference='Continue'
$D = Split-Path (Split-Path $PSScriptRoot -Parent) -Parent   # tooling/native -> repo root
$dev = '169.254.80.2'
$key = 'E:\project\UniXNU-xiaomipad8pro\retained\backups\usb-dev-key\dev2'
$log = Join-Path $D "logs\usb-console\$Name-com.log"
$fastboot = Join-Path $D 'out\pt33\platform-tools\fastboot.exe'
function SshRemote([string]$cmd,[int]$tries=1,[int]$waitS=12){
  for($i=1;$i -le $tries;$i++){
    arp -d $dev 2>$null | Out-Null
    $out = & ssh -p 2222 -i $key -o StrictHostKeyChecking=no -o UserKnownHostsFile=NUL -o BatchMode=yes -o LogLevel=ERROR -o ConnectTimeout=$waitS "root@$dev" $cmd 2>&1 | Out-String
    if($out -notmatch 'refused|timed out|No route|closed'){ return @{ok=$true;text=$out} }
    if($i -lt $tries){ Start-Sleep -Seconds 25 }
  }
  return @{ok=$false;text=$out}
}
function StartCapture([int]$seconds){
  New-Item -ItemType Directory -Force -Path (Split-Path $log) | Out-Null
  if(Test-Path $log){ Remove-Item $log -Force }
  return Start-Process powershell.exe -WindowStyle Hidden -PassThru -ArgumentList '-NoProfile','-ExecutionPolicy','Bypass','-File',
    (Join-Path $D 'tooling\native\capture-com.ps1'),'-OutFile',$log,'-Seconds',$seconds
}
function StopCapture($p){ if($p -and -not $p.HasExited){ Stop-Process -Id $p.Id -Force -ErrorAction SilentlyContinue }; Start-Sleep -Seconds 2 }
$stamp = Get-Date -Format 'HH:mm:ss'
"### round $Name mode=$Mode host=$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')"
$m = SshRemote "printf 'PIANO-$Marker-20261128 host=WIN01\n' > /Users/piano/Desktop/$Marker.txt; sync; md5 /Users/piano/Desktop/$Marker.txt; date '+%F %T'; sysctl kern.boottime; uptime"
if(-not $m.ok){ "MARKER FAILED: $($m.text.Trim())"; exit 1 }
"M wrote: $($m.text.Trim() -replace '\s+',' ')"
switch($Mode){
  'console' { & (Join-Path $D 'tooling\native\piano-console.ps1') -Port $Port -Line 'reset' -WaitSeconds 3 | Out-Null; "console reset sent $(Get-Date -Format HH:mm:ss)" }
  'abl'     { & (Join-Path $D 'tooling\native\piano-console.ps1') -Port $Port -Line 'reset fastboot' -WaitSeconds 25 | Out-Null; "ABL requested $(Get-Date -Format HH:mm:ss)" }
  default   { $r = SshRemote '/sbin/shutdown -r +1'; "shutdown: $($r.text.Trim() -replace '\s+',' ')" }
}
$capture = StartCapture $CaptureSeconds
"capture pid=$($capture.Id) -> $log $(Get-Date -Format HH:mm:ss)"
if($Mode -eq 'abl'){
  $deadline=(Get-Date).AddSeconds(90); $seen=$false
  while((Get-Date) -lt $deadline){ $d = & $fastboot devices 2>&1 | Out-String; if($d -match $Serial){ $seen=$true; break }; Start-Sleep -Seconds 3 }
  if(-not $seen){ "fastboot device not seen; leaving the tablet in ABL"; exit 1 }
  & $fastboot -s $Serial reboot 2>&1 | Out-String | ForEach-Object { "fastboot reboot: $($_.Trim())" }
}
if($Mode -eq 'shutdown'){ Start-Sleep -Seconds 70 }
$healthy=''; $store=''; $launchd=''; $armed=''
$deadline=(Get-Date).AddSeconds(420)
while((Get-Date) -lt $deadline){
  if(Test-Path $log){
    $t = Get-Content $log -Raw -ErrorAction SilentlyContinue
    if($t){ if(-not $armed   -and $t -match '(?m)^.*piano-boot-guard: armed:.*$'){ $armed=$Matches[0] }
            if(-not $store   -and $t -match '(?m)^.*NativeRamBlock: Data store state.*$'){ $store=$Matches[0] }
            if(-not $launchd -and $t -match '(?m)^.*piano-boot-guard: exec of launchd.*$'){ $launchd=$Matches[0] }
            if(-not $healthy -and $t -match '(?m)^.*piano-boot-guard: healthy after.*$'){ $healthy=$Matches[0]; break } }
  }
  Start-Sleep -Seconds 10
}
StopCapture $capture
"armed:   $armed"
"store:   $(if($store){ ($store -replace '^.*Data store state','Data store state').Substring(0,[Math]::Min(150,$store.Length)) }else{'MISSING'})"
"launchd: $launchd"
"healthy: $(if($healthy){$healthy}else{'MISSING'})"
$r = SshRemote "date '+%F %T'; sysctl kern.boottime; uptime; cd /Users/piano/Desktop; md5 *.txt" 12
if($r.ok){ "READBACK at $(Get-Date -Format HH:mm:ss)`n$($r.text)" } else { "READBACK FAILED after retries: $($r.text.Trim())" }
"### round $Name done $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')"