# Times the piano-uefi appearance and retries one small read immediately. fastboot boot only.
$ErrorActionPreference='Continue'
$d='7ccdd855'; $pt='C:\Users\ZhangQi\AppData\Local\Android\platform-tools'; $a="$pt\adb.exe"; $f="$pt\fastboot.exe"
$reader=(Join-Path (Get-Location) 'out\no-demura-control\reader.img')
function WaitF($s,$sec){$u=(Get-Date).AddSeconds($sec); do{ $r=& $f devices 2>&1; if($r -match "^$s\s"){return $true}; Start-Sleep -Milliseconds 400 }while((Get-Date) -lt $u); return $false}
if(!((& $f devices) -match "^$d\s")){ & $a -s $d reboot bootloader | Out-Null }
if(!(WaitF $d 60)){ 'no fastboot'; exit 1 }
$t0=Get-Date
& $f -s $d boot $reader
"reader boot rc=$LASTEXITCODE"
$seen=$false
$u=(Get-Date).AddSeconds(120)
while((Get-Date) -lt $u){
  $r=(& $f devices 2>&1) -join ' '
  if($r -match 'piano-uefi'){ "piano-uefi after {0:N1}s" -f ((Get-Date)-$t0).TotalSeconds; $seen=$true; break }
  Start-Sleep -Milliseconds 300
}
if($seen){
  foreach($i in 1..3){
    $o=(& $f -s piano-uefi getvar product 2>&1 | Out-String).Trim()
    "getvar[$i]: $o"
    if($o -notmatch 'FAILED|error'){ break }
    Start-Sleep -Seconds 1
  }
  foreach($i in 1..3){
    $o=(& $f -s piano-uefi oem dump 9cb00000 1000 2>&1 | Out-String).Trim()
    "dump1k[$i]: $o"
    if($o -notmatch 'FAILED|error'){ break }
    Start-Sleep -Seconds 1
  }
} else { 'piano-uefi never appeared' }
Start-Sleep -Seconds 2
& $f devices
