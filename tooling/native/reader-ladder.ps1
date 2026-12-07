$ErrorActionPreference='Continue'
$d='7ccdd855'; $pt='C:\Users\ZhangQi\AppData\Local\Android\platform-tools'; $a="$pt\adb.exe"; $f="$pt\fastboot.exe"
Set-Location 'E:\project\UniXNU-xiaomipad8pro\out\no-demura-control'
function Wait-Fast($serial,$seconds){$until=(Get-Date).AddSeconds($seconds); do {if((& $f devices) -match "^$serial\s"){return $true}; Start-Sleep -Milliseconds 500} while((Get-Date) -lt $until); return $false}
& $a -s $d reboot bootloader | Out-Null
if(!(Wait-Fast $d 60)){ 'no fastboot'; exit 1 }
& $f -s $d boot reader.img 2>&1 | Out-Null
if(!(Wait-Fast 'piano-uefi' 30)){ 'reader not up'; exit 1 }
'reader up'
foreach($sz in 256,4096,65536,1048576,7340032){
  $h='{0:x}' -f $sz
  $out = & $f -s piano-uefi oem dump 9cb00000 $h 2>&1
  "dump $sz -> rc=$LASTEXITCODE : " + (($out | Select-Object -First 1) -join ' ')
  if(!(Wait-Fast 'piano-uefi' 3)){ "reader gone after $sz"; break }
}
$o = & $f -s piano-uefi oem log 2>&1
"oem log rc=$LASTEXITCODE : " + (($o | Select-Object -First 2) -join ' | ')
