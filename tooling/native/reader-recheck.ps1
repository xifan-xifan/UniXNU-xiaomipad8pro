$ErrorActionPreference='Continue'
$d='7ccdd855'; $pt='C:\Users\ZhangQi\AppData\Local\Android\platform-tools'; $a="$pt\adb.exe"; $f="$pt\fastboot.exe"
Set-Location 'E:\project\UniXNU-xiaomipad8pro\out\no-demura-control'
function Wait-Fast($serial,$seconds){$until=(Get-Date).AddSeconds($seconds); do {if((& $f devices) -match "^$serial\s"){return $true}; Start-Sleep -Milliseconds 500} while((Get-Date) -lt $until); return $false}
& $a -s $d reboot bootloader | Out-Null
if(!(Wait-Fast $d 60)){ 'no fastboot'; exit 1 }
"fastboot devices:"; & $f devices
$t0=Get-Date
& $f -s $d boot boot-piano-ufs230cfg.img
"boot rc=$LASTEXITCODE"
$r=Wait-Fast $d 320
"returned={0} after {1:N1}s" -f $r, ((Get-Date)-$t0).TotalSeconds
& $f -s $d reboot bootloader | Out-Null
Start-Sleep -Seconds 6
Wait-Fast $d 60 | Out-Null
"devices before reader:"; & $f devices
& $f -s $d boot reader.img 2>&1
"reader boot rc=$LASTEXITCODE"
$u=Wait-Fast 'piano-uefi' 30
"piano-uefi appeared={0}" -f $u
"devices during reader:"; & $f devices
if($u){
  & $f -s piano-uefi oem dump 9cb00000 700000 2>&1 | Select-Object -First 3
  "dump rc=$LASTEXITCODE"
  & $f -s piano-uefi get_staged ufs230-console.bin 2>&1 | Select-Object -First 3
  "get rc=$LASTEXITCODE"
}
