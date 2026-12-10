# Send one line to one of the tablet's CDC-ACM ports and print what comes back, without deciding what the port is.
# Port 0 is the kernel's console monitor (piano-usb=2: it answers 'help'); port 1 is the user pipe (/dev/pianousb).
# tooling/native/piano-shell.ps1 finds the user pipe by itself and refuses to send anything to the monitor; this names the port.
#   tooling/native/piano-console.ps1 -Port COM5 -Line help -WaitSeconds 10
param([Parameter(Mandatory=$true)][string]$Port,[Parameter(Mandatory=$true)][string]$Line,[int]$WaitSeconds=15,[string]$OutFile='',[int]$PrintLines=0,[switch]$NoReply,[switch]$PassThrough)
$sp=New-Object IO.Ports.SerialPort -ArgumentList @($Port,115200,'None',8,'One')
$sp.ReadBufferSize=1048576; $sp.ReadTimeout=200; $sp.WriteTimeout=3000; $sp.DtrEnable=$true; $sp.RtsEnable=$true
# A resident console capture (capture-com.ps1 -Resident) may be holding the ports; announce ourselves with the same
# marker it watches, give it a moment to let go, and only then open.
# Anchored on this script's own directory rather than the caller's working directory, so the marker is the same file the
# resident capture watches even when a round is started from somewhere else.
$pause = Join-Path (Join-Path (Split-Path (Split-Path $PSScriptRoot -Parent) -Parent) 'logs\usb-console') '.busy'

# -NoReply: the resident console capture types the line and its file is the record, so the ports never change hands.
# The reason is the parks that lost the console's last words to a handover (2026-12-06 07:07 and 13:23): a sender takes
# the marker, opens nothing, and the board prints its panic into a window in which no one holds the port. A sender that
# does not need the reply back asks through the capture instead; if no capture answers, this opens the port itself.
$box = Join-Path (Split-Path -Parent $pause) '.send'
$boxDone = Join-Path (Split-Path -Parent $pause) '.sent'
if ($NoReply) {
  Remove-Item $box,$boxDone -Force -ErrorAction SilentlyContinue
  Set-Content -Path $box -Value ('port=' + $Port + "`n" + $Line)
  $until = (Get-Date).AddSeconds(12)
  while ((Get-Date) -lt $until) { if (Test-Path $boxDone) { break }; Start-Sleep -Milliseconds 120 }
  $reply = ''
  if (Test-Path $boxDone) { $reply = (Get-Content $boxDone -TotalCount 1 -ErrorAction SilentlyContinue) }
  if ($reply -match ('(?m)^\S+ ' + [regex]::Escape($Port) + ' ([1-9][0-9]*) ')) {
    Write-Output ('sent by the resident capture: ' + $reply)
    exit 0
  }
  Remove-Item $box -Force -ErrorAction SilentlyContinue
  Write-Output ('no resident capture answered the mailbox in 12 s, opening ' + $Port + ' itself')
}
# The resident capture only looks at the marker between its read segments, and those segments run 20 to 30 s, so a sender
# that waits half a minute loses the coin flip: ul224's Android leg (2026-12-11 03:29) typed nothing at all, and the round
# went on believing it had asked for ABL. Wait long enough for a whole segment boundary plus a retry.
$giveup = (Get-Date).AddSeconds(90)
while ($true) {
  if (-not (Test-Path (Split-Path -Parent $pause))) { New-Item -ItemType Directory -Path (Split-Path -Parent $pause) | Out-Null }
  Set-Content -Path $pause -Value ("$PID piano-console $Port")
  Start-Sleep -Milliseconds 700
  try { $sp.Open(); break } catch {
    if ((Get-Date) -gt $giveup) {
      # Say it and leave with a code: a throw here travelled through the caller's & call as a terminating exception and
      # killed slot-rearm's ABL wait at 13:56, which is the opposite of what a best-effort verb is for. A port that has
      # stopped existing (the gadget is gone in ABL fastboot) is a normal answer for a sender that asked through the
      # mailbox and fell back.
      Write-Output ('cannot open ' + $Port + ' : ' + $_.Exception.Message)
      exit 4
    }
  }
}
try{
  $sp.DiscardInBuffer()
  $sp.Write($Line + "`r")
  $sb=New-Object Text.StringBuilder; $end=(Get-Date).AddSeconds($WaitSeconds); $last=Get-Date
  while((Get-Date) -lt $end){
    if($sp.BytesToRead -gt 0){
      $n=$sp.BytesToRead; $b=New-Object byte[] $n; $r=$sp.Read($b,0,$n)
      $sb.Append([Text.Encoding]::UTF8.GetString($b,0,$r)) | Out-Null; $last=Get-Date
    } elseif($sb.Length -gt 0 -and ((Get-Date)-$last).TotalMilliseconds -ge 1500){ break }
    Start-Sleep -Milliseconds 30
  }
  $text=$sb.ToString()
  if($OutFile -ne ''){ [IO.File]::AppendAllText($OutFile,$text) }
  # The monitor streams driver telemetry at about 35 KB/s, so a 20 s look is already hundreds of kilobytes, and every
  # caller that only wanted one reply was paying for all of it. A round that asked for a file keeps every byte there;
  # what it gets on stdout is the tail. A caller that reads stdout as the record (cold-boot-round's shell trigger,
  # which matches a shutdown line that arrives early) has no -OutFile and still sees the whole capture, and
  # -PassThrough opts back in for anyone who wants the dump even with a file.
  $tail = $PrintLines
  if (-not $PSBoundParameters.ContainsKey('PrintLines') -and $OutFile -ne '' -and -not $PassThrough) { $tail = 20 }
  if ($PassThrough -or $tail -le 0) { $text }
  else {
    $keep = @($text -split "`r`n|`n" | Where-Object { $_.Trim() })
    if ($keep.Count -gt $tail) { $keep = $keep[($keep.Count - $tail)..($keep.Count - 1)] }
    $keep
  }
} finally { try { $sp.Close() } catch { } if (Test-Path $pause) { Remove-Item $pause -Force -ErrorAction SilentlyContinue } }
