$ErrorActionPreference='Continue'
$d='7ccdd855'; $pt='C:\Users\ZhangQi\AppData\Local\Android\platform-tools'; $a="$pt\adb.exe"; $f="$pt\fastboot.exe"
Set-Location 'E:\project\UniXNU-xiaomipad8pro\out\no-demura-control'
function Wait-Fast($serial,$seconds){$until=(Get-Date).AddSeconds($seconds); do {if((& $f devices) -match "^$serial\s"){return $true}; Start-Sleep -Milliseconds 500} while((Get-Date) -lt $until); return $false}
& $a -s $d reboot bootloader | Out-Null
if(!(Wait-Fast $d 60)){ 'no fastboot'; exit 1 }
& $f -s $d boot reader.img 2>&1 | Out-Null
Wait-Fast 'piano-uefi' 30 | Out-Null
function Pnp { Get-PnpDevice -PresentOnly -ErrorAction SilentlyContinue | Where-Object {$_.InstanceId -match 'VID_1209'} | ForEach-Object { "$($_.Status)/$($_.Problem)/$($_.InstanceId)" } }
"before: " + ((Pnp) -join ' | ')
$p = Start-Process -FilePath $f -ArgumentList @('-s','piano-uefi','oem','log') -NoNewWindow -PassThru -RedirectStandardOutput dump-out.txt -RedirectStandardError dump-err.txt
Start-Sleep -Seconds 2
"during: " + ((Pnp) -join ' | ')
$p | Wait-Process -Timeout 20 -ErrorAction SilentlyContinue
if(!$p.HasExited){ $p | Stop-Process -Force }
"after: " + ((Pnp) -join ' | ')
"stdout: " + ((Get-Content dump-out.txt -ErrorAction SilentlyContinue) -join ' | ')
"stderr: " + ((Get-Content dump-err.txt -ErrorAction SilentlyContinue) -join ' | ')
