$ErrorActionPreference='Continue'
$d='7ccdd855'; $pt='C:\Users\ZhangQi\AppData\Local\Android\platform-tools'; $a="$pt\adb.exe"; $f="$pt\fastboot.exe"
Set-Location 'E:\project\UniXNU-xiaomipad8pro\out\no-demura-control'
function Wait-Fast($serial,$seconds){$u=(Get-Date).AddSeconds($seconds); do{if((& $f devices) -match "^$serial\s"){return $true}; Start-Sleep -Milliseconds 400} while((Get-Date) -lt $u); return $false}
function Pnp { (Get-PnpDevice -PresentOnly -ErrorAction SilentlyContinue | Where-Object {$_.InstanceId -match 'VID_1209'} | ForEach-Object { "$($_.Status|Out-String)/$($_.Class)/$($_.FriendlyName)/$($_.InstanceId)" }) -join ' ;; ' }
Get-Process fastboot -ErrorAction SilentlyContinue | Stop-Process -Force
& $a -s $d reboot bootloader | Out-Null
if(!(Wait-Fast $d 60)){ 'no fastboot'; exit 1 }
$t0=Get-Date
& $f -s $d boot reader.img 2>&1 | Out-Null
"reader boot rc=$LASTEXITCODE"
if(!(Wait-Fast 'piano-uefi' 40)){ 'reader not up'; exit 1 }
"uefi at {0:N1}s" -f ((Get-Date)-$t0).TotalSeconds
"pnp: " + (Pnp)
$j = Start-Job -ScriptBlock { param($f) & $f -s piano-uefi getvar product 2>&1 | Out-String } -ArgumentList $f
Wait-Job $j -Timeout 25 | Out-Null
if($j.State -eq 'Running'){ Stop-Job $j; 'getvar still running after 25s (hung)'; Stop-Process -Id (Get-Process fastboot -ErrorAction SilentlyContinue).Id -Force -ErrorAction SilentlyContinue } else { 'getvar finished: ' + ($j|Receive-Job) }
Remove-Job $j -Force
"pnp after: " + (Pnp)
& $f devices
