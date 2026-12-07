$ErrorActionPreference='Continue'
$d='7ccdd855'; $pt='E:\project\UniXNU-xiaomipad8pro\out\pt33\platform-tools'; $f="$pt\fastboot.exe"; $a="$pt\adb.exe"
Set-Location (Join-Path $PSScriptRoot '..\..\out\no-demura-control')
function Fast($serial,$seconds){$until=(Get-Date).AddSeconds($seconds); do{ $r=(& $f devices 2>&1) -join ' '; if($r -match "(^|\s)$([regex]::Escape($serial))(\s|$)"){return $true}; Start-Sleep -Milliseconds 500 }while((Get-Date) -lt $until); return $false}
if(-not (Fast $d 3)){ & $a -s $d reboot bootloader 2>&1 | Out-String | Out-Null }
if(!(Fast $d 90)){ 'no fastboot'; exit 2 }
& $f -s $d boot reader.img 2>&1 | Out-String | Out-Null
if(!(Fast 'piano-uefi' 40)){ 'no reader'; exit 3 }
Start-Sleep -Seconds 2
"--- oem log"; $r=((& $f -s piano-uefi oem log 2>&1 | Out-String).Trim()); "rc=$LASTEXITCODE : $r"
$r2=((& $f -s piano-uefi get_staged reader-fw.log 2>&1 | Out-String).Trim()); "get_staged rc=$LASTEXITCODE : $r2"
if(Test-Path reader-fw.log){ "fwlog bytes=$((Get-Item reader-fw.log).Length)"; Get-Content reader-fw.log -Tail 10 }
