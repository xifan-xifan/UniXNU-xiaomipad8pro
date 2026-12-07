param([string]$addr,[string]$size,[string]$label)
$ErrorActionPreference='Continue'
$d='7ccdd855'; $pt='E:\project\UniXNU-xiaomipad8pro\out\pt33\platform-tools'; $f="$pt\fastboot.exe"; $a="$pt\adb.exe"
Set-Location (Join-Path $PSScriptRoot '..\..\out\no-demura-control')
Start-Transcript -Path "dump-$label-live.log" -Force | Out-Null
function Fast($serial,$seconds){$until=(Get-Date).AddSeconds($seconds); do{ $r=(& $f devices 2>&1) -join ' '; if($r -match "(^|\s)$([regex]::Escape($serial))(\s|$)"){return $true}; Start-Sleep -Milliseconds 400 }while((Get-Date) -lt $until); return $false}
try {
  $h=(Get-FileHash boot-piano-ufs264cfg.img).Hash
  if($h -ne 'D74FAD3A4B8425BBC3FE929C776A985EAA2A69AADBA30770CC7BAF63B1E83A4A'){throw "image identity $h"}
  if((& $a -s $d get-state 2>&1) -match 'device'){
    & $a -s $d reboot bootloader 2>&1 | Out-String
    if(!(Fast $d 90)){ 'no fastboot after adb reboot'; exit 2 }
  }
  if(!(Fast $d 5)){ 'no fastboot device'; exit 2 }
  $t0=Get-Date
  & $f -s $d boot boot-piano-ufs264cfg.img 2>&1 | Out-String | Out-Null
  $returned=Fast $d 150
  "PROBE fastboot-after {0:N1} s returned={1}" -f ((Get-Date)-$t0).TotalSeconds,$returned
  if(!$returned){ 'test image never returned'; exit 3 }
  & $f -s $d reboot bootloader | Out-Null
  Start-Sleep -Seconds 6
  if(!(Fast $d 60)){ 'no fastboot after reboot bootloader'; exit 4 }
  & $f -s $d boot reader.img 2>&1 | Out-String | Out-Null
  if(!(Fast 'piano-uefi' 30)){ 'piano-uefi did not appear'; exit 5 }
  Start-Sleep -Milliseconds 1200
  $out=((& $f -s piano-uefi oem dump $addr $size 2>&1 | Out-String).Trim())
  "dump $label $addr $size rc=$LASTEXITCODE : $out"
  if($LASTEXITCODE -eq 0){
    & $f -s piano-uefi get_staged "$label.bin" 2>&1 | Out-String | Out-Null
    $fi=Get-Item "$label.bin" -ErrorAction SilentlyContinue
    if($fi){ "staged $label.bin $($fi.Length) sha=$((Get-FileHash $label.bin).Hash)" }
  }
  if(Fast 'piano-uefi' 1){ & $f -s piano-uefi reboot 2>&1 | Out-String | Out-Null }
} finally { Stop-Transcript | Out-Null }
