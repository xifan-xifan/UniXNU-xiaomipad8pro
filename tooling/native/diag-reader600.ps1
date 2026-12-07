$ErrorActionPreference='Continue'
$d='7ccdd855'; $pt='C:\Users\ZhangQi\AppData\Local\Android\platform-tools'; $a="$pt\adb.exe"; $f="$pt\fastboot.exe"
Set-Location 'E:\project\UniXNU-xiaomipad8pro\out\no-demura-control'
function Wait-Fast($serial,$seconds){$u=(Get-Date).AddSeconds($seconds); do{if((& $f devices) -match "^$serial\s"){return $true}; Start-Sleep -Milliseconds 400} while((Get-Date) -lt $u); return $false}
Get-Process fastboot -ErrorAction SilentlyContinue | Stop-Process -Force
& $a -s $d reboot bootloader | Out-Null
if(!(Wait-Fast $d 60)){ 'no fastboot'; exit 1 }
$t0=Get-Date
& $f -s $d boot reader600.img 2>&1 | Out-Null
"reader600 boot rc=$LASTEXITCODE"
if(!(Wait-Fast 'piano-uefi' 40)){ 'reader not up'; exit 1 }
"uefi at {0:N1}s" -f ((Get-Date)-$t0).TotalSeconds
foreach($wait in 0,20){
  Start-Sleep -Seconds $wait
  "--- try after {0:N1}s total" -f ((Get-Date)-$t0).TotalSeconds
  $j = Start-Job -ScriptBlock { param($f) & $f -s piano-uefi getvar version 2>&1 | Out-String } -ArgumentList $f
  Wait-Job $j -Timeout 30 | Out-Null
  if($j.State -eq 'Running'){ Stop-Job $j; 'HUNG 30s' } else { 'ANS: ' + (($j|Receive-Job) -join ' ') }
  Remove-Job $j -Force
  & $f devices
}
