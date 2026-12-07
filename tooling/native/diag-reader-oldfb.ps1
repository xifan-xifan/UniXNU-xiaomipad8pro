$ErrorActionPreference='Continue'
$d='7ccdd855'; $old='E:\project\UniXNU-xiaomipad8pro\out\pt33\platform-tools\fastboot.exe'; $adb='C:\Users\ZhangQi\AppData\Local\Android\platform-tools\adb.exe'
Set-Location 'E:\project\UniXNU-xiaomipad8pro\out\no-demura-control'
function Wait-Fast($exe,$serial,$seconds){$until=(Get-Date).AddSeconds($seconds); do {if((& $exe devices 2>$null) -match "^$serial\s"){return $true}; Start-Sleep -Milliseconds 400} while((Get-Date) -lt $until); return $false}
& $adb -s $d reboot bootloader 2>&1 | Out-String
if(!(Wait-Fast $old $d 90)){throw 'ABL missing'}
& $old -s $d boot reader.img 2>&1 | Out-String
if(!(Wait-Fast $old 'piano-uefi' 45)){throw 'reader missing'}
'=== devices ==='
& $old devices 2>&1 | Out-String
'=== getvar product ==='
& $old -s piano-uefi getvar product 2>&1 | Out-String
'=== oem log ==='
& $old -s piano-uefi oem log 2>&1 | Out-String
'=== get_staged ==='
& $old -s piano-uefi get_staged ufs-diag-old.log 2>&1 | Out-String
if(Test-Path ufs-diag-old.log){Get-Item ufs-diag-old.log | Select-Object Length}
'sleep to menu reset'
Start-Sleep 70
& $old devices 2>&1 | Out-String
