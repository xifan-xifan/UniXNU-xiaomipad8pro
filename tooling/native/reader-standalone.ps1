$ErrorActionPreference='Continue'
$d='7ccdd855'; $pt='C:\Users\ZhangQi\AppData\Local\Android\platform-tools'; $a="$pt\adb.exe"; $f="$pt\fastboot.exe"
Set-Location 'E:\project\UniXNU-xiaomipad8pro\out\no-demura-control'
function Wait-Fast($serial,$seconds){$until=(Get-Date).AddSeconds($seconds); do {if((& $f devices) -match "^$serial\s"){return $true}; Start-Sleep -Milliseconds 500} while((Get-Date) -lt $until); return $false}
& $a -s $d reboot bootloader | Out-Null
if(!(Wait-Fast $d 60)){ 'no fastboot'; exit 1 }
'abl up'
& $f -s $d boot reader.img 2>&1 | Out-Null
"reader appeared=" + (Wait-Fast 'piano-uefi' 30)
$o = & $f -s piano-uefi oem dump 9cb00000 1000 2>&1
"dump rc=$LASTEXITCODE " + (($o | Select-Object -First 1) -join ' ')
if(Wait-Fast 'piano-uefi' 3){ $g = & $f -s piano-uefi get_staged probe-1k.bin 2>&1; "get rc=$LASTEXITCODE " + (($g|Select-Object -First 1) -join ' ') } else { 'reader vanished' }
