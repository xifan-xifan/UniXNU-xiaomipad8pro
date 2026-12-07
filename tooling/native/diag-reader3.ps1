# Reader trip in the exact order of the successful captures: first command is oem dump. fastboot boot only.
$ErrorActionPreference='Continue'
$d='7ccdd855'; $pt='C:\Users\ZhangQi\AppData\Local\Android\platform-tools'; $a="$pt\adb.exe"; $f="$pt\fastboot.exe"
$reader=(Join-Path (Get-Location) 'out\no-demura-control\reader.img')
function WaitF($s,$sec){$u=(Get-Date).AddSeconds($sec); do{ $r=& $f devices 2>&1; if($r -match "^$s\s"){return $true}; Start-Sleep -Milliseconds 400 }while((Get-Date) -lt $u); return $false}
if(!((& $f devices) -match "^$d\s")){ & $a -s $d reboot bootloader | Out-Null }
if(!(WaitF $d 60)){ 'no fastboot'; exit 1 }
$t0=Get-Date
& $f -s $d boot $reader
"reader boot rc=$LASTEXITCODE"
$u=(Get-Date).AddSeconds(120); $seen=$false
while((Get-Date) -lt $u){ $r=(& $f devices 2>&1) -join ' '; if($r -match 'piano-uefi'){ "piano-uefi after {0:N1}s" -f ((Get-Date)-$t0).TotalSeconds; $seen=$true; break }; Start-Sleep -Milliseconds 250 }
if($seen){
  $o=(& $f -s piano-uefi oem dump 9cb00000 700000 2>&1 | Out-String)
  "dump rc=$LASTEXITCODE : $($o.Trim())"
  if($LASTEXITCODE -eq 0){
    & $f -s piano-uefi get_staged ufs227-console.bin 2>&1 | Out-String
    & $f -s piano-uefi oem dump 8c5945000 21200 2>&1 | Out-String
    & $f -s piano-uefi get_staged ufs227-panic.bin 2>&1 | Out-String
    Get-ChildItem ufs227-console.bin,ufs227-panic.bin -ErrorAction SilentlyContinue | Select-Object Name,Length
  }
} else { 'piano-uefi never appeared' }
