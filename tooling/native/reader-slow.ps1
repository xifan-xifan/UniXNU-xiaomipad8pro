$ErrorActionPreference='Continue'
$d='7ccdd855'; $pt='C:\Users\ZhangQi\AppData\Local\Android\platform-tools'; $a="$pt\adb.exe"; $f="$pt\fastboot.exe"
Set-Location 'E:\project\UniXNU-xiaomipad8pro\out\no-demura-control'
function Wait-Fast($serial,$seconds){$until=(Get-Date).AddSeconds($seconds); do {if((& $f devices) -match "^$serial\s"){return $true}; Start-Sleep -Milliseconds 500} while((Get-Date) -lt $until); return $false}
& $a -s $d reboot bootloader | Out-Null
if(!(Wait-Fast $d 60)){ 'no fastboot'; exit 1 }
& $f -s $d boot reader.img 2>&1 | Out-Null
"reader appeared=" + (Wait-Fast 'piano-uefi' 30)
Start-Sleep -Seconds 15
"after 15s: " + ((& $f devices) -join ',')
for($i=0;$i -lt 3;$i++){
  $v = & $f -s piano-uefi getvar product 2>&1
  "try$i rc=$LASTEXITCODE " + (($v | Select-Object -First 1) -join ' ')
  if($LASTEXITCODE -eq 0){ break }
  Start-Sleep -Seconds 5
}
