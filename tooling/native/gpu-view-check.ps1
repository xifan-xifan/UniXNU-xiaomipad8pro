# Is our Metal plugin where a SANDBOXED process is allowed to map it, and did anything get denied since boot?
#
# Why this exists as its own tool: the plugin has always loaded for a plain uid-501 process, so `piano-metal-devices` answers
# Adreno 830 and every host-side probe looked healthy, while WebKit's GPU process was refused `file-map-executable` on
# /Library/GPUBundles/NativeAdrenoMetal.bundle and Safari silently dropped every primitive that needs GPU compositing - CSS
# opacity on a group, mask-image, mix-blend-mode - which is why bilibili's white control glyphs looked transparent
# (docs/results-2026-12-06-the-gpu-sandbox-was-the-one-door-between-safari-and-the-adreno.md). The k27 kernel's
# sheng-gpu-addon=1 shows /private/var/ngpu/addons read-only as a union view over /System/Library/Extensions, the one plugin
# directory GPUProcess.sb may map (tooling/userland/stage.py), so the seed's own copy must be OUT of /Library/GPUBundles,
# which IOGPU searches first. This tool grades that whole arrangement in one line; the pixels it implies are graded by
# tooling/native/ink-ladder-check.ps1, and acceptance-summary.ps1 keeps both rows.
#
#   tooling/native/gpu-view-check.ps1                  # kernel switch, view, plugin, hidden seed copy, denials since boot
#   tooling/native/gpu-view-check.ps1 -DenialMinutes 30
param([string]$Board = '192.168.31.98', [int]$SshPort = 2222, [string]$Key = 'retained\backups\usb-dev-key\dev2',
      [string]$Tag = 'gpuview', [int]$DenialMinutes = 12, [int]$MinBytes = 10000000, [string]$Log = '')
$ErrorActionPreference = 'Continue'
Set-Location (Join-Path $PSScriptRoot '..\..')
$UKH = '-oUserKnownHostsFile=' + $env:TEMP + '\piano-known-hosts'
$KH = $env:TEMP + '\piano-known-hosts'
$SSH = @('-n','-p',"$SshPort",'-i',$Key,'-o','StrictHostKeyChecking=no',$UKH,'-o','BatchMode=yes','-o','LogLevel=ERROR','-o','ConnectTimeout=10','-o','ServerAliveInterval=5','-o','ServerAliveCountMax=2')
if (-not $Log) { $Log = 'logs\' + $Tag + '-gpu-view.log' }
function L([string]$m) { $line = (Get-Date -Format 'HH:mm:ss') + ' | ' + $m; Add-Content -Path $Log -Value $line; $line }
function SH([string]$c) { ((& ssh @SSH ('root@' + $Board) $c 2>&1) | ForEach-Object { "$_" }) }
if ((SH 'echo GV_UP') -notmatch 'GV_UP') { L 'FAIL: the board does not answer ssh'; exit 2 }
$fail = 0

$knob = SH 'sysctl kern.bootargs | grep -c sheng-gpu-addon'
if (($knob -join '').Trim() -ne '1') { $fail++; L 'kernel switch: FAIL - the line carries no sheng-gpu-addon=1, so no view is mounted' }
else { L 'kernel switch: ok - sheng-gpu-addon=1 is live' }

$view = SH 'mount | grep Library/Extensions | grep bindfs'
if (($view -join '') -match 'bindfs.*read-only.*union') { L ('view: ok - ' + ($view -join '').Trim()) }
else { $fail++; L ('view: FAIL - /System/Library/Extensions is not the read-only union view (' + (($view -join '')).Trim() + ')') }

$plugin = SH 'stat -f %z /System/Library/Extensions/NativeAdrenoMetal.bundle/Contents/MacOS/NativeAdrenoMetal 2>/dev/null; shasum -a 256 /System/Library/Extensions/NativeAdrenoMetal.bundle/Contents/MacOS/NativeAdrenoMetal 2>/dev/null | cut -c1-16'
$bytes = 0; $sum = ''
if ($plugin.Count -ge 1) { $bytes = [int](($plugin[0] -replace '[^0-9]','')) }
if ($plugin.Count -ge 2) { $sum = $plugin[1].Trim() }
if ($bytes -ge $MinBytes) { L ('plugin: ok - ' + [string]$bytes + ' bytes through the view, sha256 ' + $sum) }
else { $fail++; L ('plugin: FAIL - no NativeAdrenoMetal Mach-O of ' + [string]$MinBytes + ' bytes at the view path (' + (($plugin -join ' / ')) + ')') }

$seed = SH 'test -d /Library/GPUBundles/NativeAdrenoMetal.bundle && echo PRESENT || echo HIDDEN'
if (($seed -join '').Trim() -eq 'HIDDEN') { L 'search order: ok - the seed copy in /Library/GPUBundles is hidden, so IOGPU falls through to the view' }
else { $fail++; L 'search order: FAIL - /Library/GPUBundles still holds the bundle, and IOGPU searches it first: a sandboxed helper is refused there and never reaches the view' }

$mins = [string]$DenialMinutes
$den = SH ('log show --last {0}m --style compact 2>/dev/null | grep violation | grep file-map-executable | grep NativeAdrenoMetal | wc -l' -f $mins)
$denials = -1
$last = @($den) | Select-Object -Last 1
if ("$last" -match '^\s*(\d+)\s*$') { $denials = [int]$Matches[1] }
if ($denials -lt 0) { $fail++; L ('denials: FAIL - the board did not answer with a count: ' + (($den | Select-Object -Last 2) -join ' / ')) }
elseif ($denials -eq 0) { L ('denials: ok - no file-map-executable refusal naming the plugin in the last ' + $mins + ' min') }
else { $fail++; L ('denials: FAIL - ' + [string]$denials + ' file-map-executable refusal(s) naming the plugin in the last ' + $mins + ' min') }

L ('verdict: ' + $(if ($fail) { "FAIL - $fail of 5 legs are wrong; the pixels follow the same door (tooling/native/ink-ladder-check.ps1)" } else { 'ok - the plugin sits where a sandboxed helper may map it, and nothing was refused' }))
exit $(if ($fail) { 1 } else { 0 })
