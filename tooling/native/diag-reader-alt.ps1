$ErrorActionPreference='Continue'
$d='7ccdd855'; $pt='C:\Users\ZhangQi\AppData\Local\Android\platform-tools'; $a="$pt\adb.exe"; $f="$pt\fastboot.exe"
Set-Location 'E:\project\UniXNU-xiaomipad8pro'
function Wait-Fast($serial,$seconds){$until=(Get-Date).AddSeconds($seconds); do {if((& $f devices 2>$null) -match "^$serial\s"){return $true}; Start-Sleep -Milliseconds 400} while((Get-Date) -lt $until); return $false}
& $a -s $d reboot bootloader | Out-Null
if(!(Wait-Fast $d 90)){throw 'ABL missing'}
& $f -s $d boot out\boot-piano-uefi-ram-menu-isolated.img 2>&1 | Out-String
if(!(Wait-Fast 'piano-uefi' 45)){ 'no piano-uefi'; exit }
'try oem log'
& $f -s piano-uefi oem log 2>&1 | Out-String
& $f -s piano-uefi getvar product 2>&1 | Out-String
'sleep 75'
Start-Sleep 75
& $a devices
