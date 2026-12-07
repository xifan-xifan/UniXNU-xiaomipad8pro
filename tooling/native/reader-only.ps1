$ErrorActionPreference='Continue'
$d='7ccdd855'; $pt='E:\project\UniXNU-xiaomipad8pro\out\pt33\platform-tools'; $f="$pt\fastboot.exe"; $a="$pt\adb.exe"
Set-Location (Join-Path $PSScriptRoot '..\..\out\no-demura-control')
Start-Transcript -Path reader-only-live.log -Force | Out-Null
function Fast($serial,$seconds){$until=(Get-Date).AddSeconds($seconds); do{ $r=(& $f devices 2>&1) -join ' '; if($r -match "(^|\s)$([regex]::Escape($serial))(\s|$)"){return $true}; Start-Sleep -Milliseconds 500 }while((Get-Date) -lt $until); return $false}
try{
  & $a -s $d reboot bootloader 2>&1 | Out-String | Out-Null
  if(!(Fast $d 90)){ 'no fastboot'; exit 2 }
  Start-Sleep -Seconds 3
  & $f -s $d boot reader.img 2>&1 | Out-String | Out-Null
  if(!(Fast 'piano-uefi' 40)){ 'no reader'; exit 3 }
  Start-Sleep -Seconds 3
  "devices:"; (& $f devices)
  $out=((& $f -s piano-uefi oem dump 9cb00000 1000 2>&1 | Out-String).Trim())
  "dump rc=$LASTEXITCODE : $out"
  if($LASTEXITCODE -eq 0){ & $f -s piano-uefi get_staged "reader-ctrl.bin" 2>&1 | Out-String | Out-Null; $fi=Get-Item reader-ctrl.bin -EA SilentlyContinue; if($fi){"staged $($fi.Length) sha=$((Get-FileHash reader-ctrl.bin).Hash)"} }
  if(Fast 'piano-uefi' 1){ & $f -s piano-uefi reboot 2>&1 | Out-String | Out-Null }
} finally { Stop-Transcript | Out-Null }
