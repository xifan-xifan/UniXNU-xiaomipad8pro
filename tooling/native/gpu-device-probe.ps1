# Which Metal device does this boot hand to WindowServer, and is it the software port?
# SkyLight composites with the first device in MTLCopyAllDevices and -acceleratorPort 0 means the software compositor
# (docs/drivers/soft-metal.md:1), so this is the line every GPU-compositing question turns on. The tool is built on the Mac
# (tooling/native/piano-metal-devices.m) and staged to /Users/Shared like piano-pointer.
#   tooling/native/gpu-device-probe.ps1 [-Board 192.168.31.98] [-Tag gpu01]
param([string]$Board = '192.168.31.98', [int]$SshPort = 2222, [string]$Key = 'retained\backups\usb-dev-key\dev2',
      [string]$Tag = 'gpudev', [string]$OutJson = '')
$ErrorActionPreference = 'Continue'
Set-Location (Join-Path $PSScriptRoot '..\..')
function Str($b) { ($b | ForEach-Object { "$_" }) -join ' ' }
function Board($c) { Str (& ssh -n -p $SshPort -i $Key -o StrictHostKeyChecking=no -o UserKnownHostsFile=$env:TEMP\piano-known-hosts -o BatchMode=yes -o LogLevel=ERROR -o ConnectTimeout=10 -o ServerAliveInterval=5 -o ServerAliveCountMax=3 "root@$Board" $c 2>&1) }
$BIN = '/Users/Shared/piano-metal-devices'
if ((Board "test -x $BIN && echo yes") -notmatch 'yes') { Write-Output 'gpu devices: REFUSE - /Users/Shared/piano-metal-devices is not on the board (build tooling/native/piano-metal-devices.m on the Mac and copy it to /Users/Shared)'; exit 3 }
$out = Board "launchctl asuser 501 $BIN"
$rc = $LASTEXITCODE
$lines = @($out -split "`r?`n" | Where-Object { $_.Trim() })
$verdict = ($lines | Where-Object { $_ -match '^verdict:' } | Select-Object -First 1)
if (-not $verdict) { $verdict = 'verdict: unreadable (' + ($lines | Select-Object -First 1) + ')' }
$bt = Board 'sysctl -n kern.boottime'
$bsec = if ($bt -match 'sec = (\d+)') { [long]$Matches[1] } else { -1 }
$knobs = Board "sysctl -n kern.bootargs | tr ' ' '\n' | grep -e '^piano-gpu' -e '^native-soft-gpu' | tr '\n' ' '"
$stage = [regex]::Match((Board 'ioreg -l -w 0 -c PianoA830'), 'piano-gpu-stage" = (\d+)')
$rec = [ordered]@{ tag = $Tag; at = (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'); board = $Board; exit = $rc;
                   verdict = $verdict; devices = @($lines | Where-Object { $_ -match '^device ' });
                   knobs = ($knobs -replace '\s+', ' ').Trim(); stage = $(if ($stage.Success) { [long]$stage.Groups[1].Value } else { -1 });
                   boot = $bsec; raw = $lines }
$json = $rec | ConvertTo-Json -Compress
if (-not $OutJson) { $OutJson = 'logs\gpu-devices-' + $Tag + '.json' }
$dir = Split-Path $OutJson; if ($dir -and -not (Test-Path $dir)) { New-Item -ItemType Directory -Force -Path $dir | Out-Null }
[IO.File]::WriteAllText($OutJson, $json)
Write-Output ('gpu devices [' + ($rec.knobs) + ' stage ' + $rec.stage + ']: ' + $verdict)
exit $(if ($rc -eq 0) { 0 } else { 1 })
