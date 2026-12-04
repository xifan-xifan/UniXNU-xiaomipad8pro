# Send one command to the tablet's user pipe (port 1, /dev/pianousb) and print the reply.
# Needs the image booted with piano-usb=2 piano-usb-shell=1 and the helper installed (docs/drivers/usb-device-debug.md T4);
# without piano-usb-shell=1 the pipe exists but nothing answers, and this tool reports "no user pipe" rather than sending
# anything to the kernel console port, whose monitor would act on what it receives.
#   tooling/native/piano-shell.ps1 -Command 'ls -l /Users/piano'
#   tooling/native/piano-shell.ps1 -Port COM6 -Command 'sync' -WaitSeconds 30
param([string]$Command='stty -a >/dev/null; echo PIANO_SHELL_ALIVE', [int]$WaitSeconds=20, [string]$Port='', [string]$OutFile='', [int]$SendQuiet=0)
$ErrorActionPreference='Continue'
# A resident console capture (capture-com.ps1 -Resident) holds the CDC-ACM ports for the whole unattended
# round, and it stands down only for the marker piano-console.ps1 writes. This tool did not write it, so every
# shell call made from inside a resident round died with "Access to the path 'COM5' is denied".
$pause = Join-Path (Join-Path (Split-Path (Split-Path $PSScriptRoot -Parent) -Parent) 'logs\usb-console') '.busy'
function Release-Pause { Remove-Item $pause -ErrorAction SilentlyContinue }
$sentinel='PIANO_SHELL_EXIT'
function ReadQuiet($sp,[int]$ms,[int]$quietMs){
  $sb=New-Object Text.StringBuilder; $last=Get-Date; $end=(Get-Date).AddMilliseconds($ms)
  while((Get-Date) -lt $end){
    if($sp.BytesToRead -gt 0){
      $n=$sp.BytesToRead; $b=New-Object byte[] $n; $r=$sp.Read($b,0,$n)
      $sb.Append([Text.Encoding]::UTF8.GetString($b,0,$r)) | Out-Null; $last=Get-Date
    } elseif(((Get-Date)-$last).TotalMilliseconds -ge $quietMs -and $sb.Length -gt 0){ break }
    Start-Sleep -Milliseconds 40
  }
  return $sb.ToString()
}
$cands=@([IO.Ports.SerialPort]::GetPortNames())
if(-not $cands -or $cands.Count -eq 0){ 'no serial ports attached (is the tablet booting with piano-usb=2?)'; exit 2 }
$shell=$null
for ($pass = 1; $pass -le 3 -and -not $shell; $pass++) {
if ($pass -gt 1) { Start-Sleep -Milliseconds 2500 }   # the resident capture needs a beat to notice the marker
foreach($name in $cands){
  if ($shell) { break }
  if($Port -ne '' -and $name -ne $Port){ continue }
  try{
    if (Test-Path (Split-Path -Parent $pause)) { } else { New-Item -ItemType Directory -Path (Split-Path -Parent $pause) | Out-Null }
    Set-Content -Path $pause -Value ("$PID piano-shell $name")
    $sp=New-Object IO.Ports.SerialPort -ArgumentList @($name,115200,'None',8,'One')
    $sp.ReadBufferSize=262144; $sp.ReadTimeout=200; $sp.WriteTimeout=2000; $sp.DtrEnable=$true; $sp.RtsEnable=$true
    $sp.Open()
  }catch{ "open failed $name : " + $_.Exception.Message; continue }
  try{
    $sp.DiscardInBuffer()
    # The probe has to be something only a shell can answer. Every port of this tablet echoes what it is given, and the
    # console monitor on port 0 answers an unknown word with its own line, so probing for a token that appears in the
    # typed text matched COM5 every time and the user pipe was never asked. p$((3*3))q comes back as p9q only from sh.
    $sp.Write("echo p`$((3*3))q`r")
    $probe=ReadQuiet $sp 3000 700
    if($probe -match 'p9q'){
      "shell: $name (probe: " + (($probe -replace '\s+',' ').Trim() -replace '^(.{0,60}).*','$1') + ')'
      $shell=$sp
      break
    }
    "no shell on $name (" + (($probe -replace '\s+',' ').Trim() -replace '^(.{0,60}).*','$1') + ')'
    $sp.Close()
  }catch{ $sp.Dispose() }
}
}
if(-not $shell){ Release-Pause; 'no user pipe answered; boot with piano-usb-shell=1 and the pianousb-shell helper'; exit 3 }
try{
  $shell.DiscardInBuffer()
  $shell.Write("stty columns 500 2>/dev/null; export PS1='P> '`r")
  ReadQuiet $shell 4000 900 | Out-Null
  $shell.Write(([string][char]3) + "`r")
  Start-Sleep -Milliseconds 150
  # The board prints a console line every few hundred milliseconds, so a read that starts cold spends its whole
  # window on heartbeat noise and never settles long enough to see the sentinel. -SendQuiet lets the buffer drain
  # and empties it right before the command, which is the only way a short sysctl read finishes inside its timeout.
  if ($SendQuiet -gt 0) { $shell.Write("`r"); Start-Sleep -Seconds $SendQuiet }
  $shell.DiscardInBuffer()
  $shell.Write($Command + "; echo " + $sentinel + "`r")
  $sb=New-Object Text.StringBuilder; $end=(Get-Date).AddSeconds($WaitSeconds)
  while((Get-Date) -lt $end){
    $chunk=ReadQuiet $shell 4000 1200
    if($chunk){ $sb.Append($chunk) | Out-Null; $nc = [regex]::Matches($sb.ToString(), [regex]::Escape($sentinel)).Count; if ($nc -ge 2) { break } }
  }
  $text=[regex]::Replace($sb.ToString(), [char]27 + '\[[0-9;?]*[a-zA-Z]', '')
  if($OutFile -ne ''){ [IO.File]::AppendAllText($OutFile, $text) }
  $text
  $nfin = [regex]::Matches($text, [regex]::Escape($sentinel)).Count
  if ($nfin -lt 2) { '(no ' + $sentinel + ' within ' + $WaitSeconds + ' s)' }
}finally{ $shell.Close(); Release-Pause }
