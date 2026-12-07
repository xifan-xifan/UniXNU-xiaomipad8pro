$ErrorActionPreference='Continue'
$d='7ccdd855'; $pt='E:\project\UniXNU-xiaomipad8pro\out\pt33\platform-tools'; $f="$pt\fastboot.exe"; $a="$pt\adb.exe"
Set-Location (Join-Path $PSScriptRoot '..\..\out\no-demura-control')
function Fast($serial,$seconds){$until=(Get-Date).AddSeconds($seconds); do{ $r=(& $f devices 2>&1) -join ' '; if($r -match "(^|\s)$([regex]::Escape($serial))(\s|$)"){return $true}; Start-Sleep -Milliseconds 500 }while((Get-Date) -lt $until); return $false}
if(-not (Fast $d 3)){ & $a -s $d reboot bootloader 2>&1 | Out-String | Out-Null; Start-Sleep -Seconds 2 }
if(!(Fast $d 90)){ 'no fastboot'; exit 2 }
& $f -s $d boot reader.img 2>&1 | Out-String | Out-Null
if(!(Fast 'piano-uefi' 40)){ 'no reader'; exit 3 }
Start-Sleep -Seconds 2
"--- oem help"; (& $f -s piano-uefi oem help 2>&1 | Out-String)
"--- oem dump small"; (& $f -s piano-uefi oem dump 9cb00000 100 2>&1 | Out-String)
"--- oem get_staged"; (& $f -s piano-uefi oem get_staged xxx.bin 2>&1 | Out-String)
"--- getvar"; (& $f -s piano-uefi getvar product 2>&1 | Out-String)
if(Fast 'piano-uefi' 1){ & $f -s piano-uefi reboot 2>&1 | Out-String | Out-Null }
