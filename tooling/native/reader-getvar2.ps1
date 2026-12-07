$ErrorActionPreference='Continue'
$d='7ccdd855'; $f='C:\Users\ZhangQi\AppData\Local\Android\platform-tools\fastboot.exe'
Set-Location 'E:\project\UniXNU-xiaomipad8pro\out\no-demura-control'
function Wait-Fast($serial,$seconds){$until=(Get-Date).AddSeconds($seconds); do {if((& $f devices) -match "^$serial\s"){return $true}; Start-Sleep -Milliseconds 500} while((Get-Date) -lt $until); return $false}
"devices: " + ((& $f devices) -join ',')
if(!(Wait-Fast $d 5)){ 'no abl'; exit 1 }
& $f -s $d reboot bootloader | Out-Null
Start-Sleep -Seconds 8
Wait-Fast $d 60 | Out-Null
"abl fresh: " + ((& $f devices) -join ',')
& $f -s $d boot reader.img 2>&1 | Out-Null
"reader appeared=" + (Wait-Fast 'piano-uefi' 30)
$v = & $f -s piano-uefi getvar product 2>&1
"getvar rc=$LASTEXITCODE " + (($v | Select-Object -First 2) -join ' | ')
