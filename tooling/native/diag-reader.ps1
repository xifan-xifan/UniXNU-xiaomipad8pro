# Diagnostic reader trip: boots reader.img, records the Windows PnP state of the UEFI fastboot device while it runs,
# then tries one small read. fastboot boot only; ends by rebooting to Android.
$ErrorActionPreference='Continue'
$d='7ccdd855'; $pt='C:\Users\ZhangQi\AppData\Local\Android\platform-tools'; $a="$pt\adb.exe"; $f="$pt\fastboot.exe"
& $a -s $d reboot bootloader | Out-Null
Start-Sleep -Seconds 12
& $f devices
& $f -s $d boot (Join-Path (Get-Location) 'out\no-demura-control\reader.img')
"reader rc=$LASTEXITCODE"
for($i=0;$i -lt 40;$i++){
  $now=Get-Date
  $dev=Get-PnpDevice -PresentOnly -ErrorAction SilentlyContinue | Where-Object {$_.InstanceId -match 'VID_1209'} | ForEach-Object { "$($_.Status)/$($_.Problem)/$($_.InstanceId)" }
  "{0:HH:mm:ss} {1}" -f $now, ($(if($dev){$dev -join ' | '}else{'none'}))
  Start-Sleep -Seconds 1
}
& $f -s piano-uefi getvar product 2>&1 | Out-String
& $f -s piano-uefi oem dump 9cb00000 1000 2>&1 | Out-String
& $f -s piano-uefi get_staged probe-1k.bin 2>&1 | Out-String


