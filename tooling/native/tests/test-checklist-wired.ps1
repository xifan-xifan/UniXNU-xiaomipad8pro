# What the acceptance table promises and what the unattended round actually runs are two different files, and for a while
# they disagreed: the table had a row for the glass effect and a row for backdrop-filter, each saying "run <script>", and
# nothing in the nightly chain ever ran either. A row nobody runs reads as `missing` forever, which is how a choppiness or a
# mute came back as something only the owner noticed. So the pair is pinned here: every switch the daily round accepts has
# to be asked for by the suite, and the two arms the owner asked for have to be reached by an actual invocation.
#   powershell -NoProfile -ExecutionPolicy Bypass -File tooling/native/tests/test-checklist-wired.ps1
$ErrorActionPreference = 'Stop'
Set-Location (Join-Path $PSScriptRoot '..\..\..')
$daily = [IO.File]::ReadAllText('tooling/native/daily-checks.ps1')
$suite = [IO.File]::ReadAllText('tooling/native/overnight-suite.ps1')
$acc = [IO.File]::ReadAllText('tooling/native/acceptance-summary.ps1')

$paramBlock = [regex]::Match($daily, 'param\((?<b>[^)]*)\)\s*\r?\n', 'Singleline').Groups['b'].Value
$switches = @([regex]::Matches($paramBlock, '\[switch\]\$(\w+)') | ForEach-Object { $_.Groups[1].Value })
if ($switches.Count -lt 5) { throw 'the daily switches were not found, so this test is reading the wrong file' }
# NowAudio is the owner saying out loud that sound is fine right now; a nightly suite that asked for it would be making
# noise on its own, which is exactly what the quiet hours forbid.
$byDesign = @('NowAudio')
$unasked = @($switches | Where-Object { ($byDesign -notcontains $_) -and ($suite -notmatch ("'-" + $_ + "'")) })
if ($unasked) { throw ('the nightly suite never asks for: ' + ($unasked -join ', ') + ' - a row nobody runs is not a check') }

$lines = @($daily -split "\r?\n")
foreach ($arm in @(@('GlassAB', 'fullscreen-leg.ps1'), @('Backdrop', 'overlay-controls-check.ps1'))) {
  $hit = @($lines | Where-Object { $_.Trim().StartsWith('& tooling') -and $_ -match ([regex]::Escape($arm[1])) -and $_ -match ('-' + $arm[0]) })
  if (-not $hit) { throw ($arm[1] + ' is never invoked with -' + $arm[0] + ', so that arm has no producer in the daily round') }
  if (-not $daily.Contains('if ($' + $arm[0] + ')')) { throw ($arm[0] + ' is no longer behind its own switch, so it would run unasked') }
}
foreach ($row in @('the same churn with the glass effect on and off', 'backdrop-filter changes the pixels behind what asks for it',
                   'sound survives the real fullscreen churn', 'a silence after a fullscreen stop does not hold for the boot')) {
  if ($acc -notmatch [regex]::Escape($row)) { throw ('the acceptance table lost its row for: ' + $row) }
}
Write-Output ('checklist wired: ' + $switches.Count + ' daily switches asked for, both owner arms produced, four rows still in the table')
