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
# The nightly suite asks for the arms, but a set written after the owner's quiet hours skips every leg that makes sound, and the
# second shift is what owes them back. It used to re-run only six of the ten switches, so the glass effect - the owner's own
# suggestion - and the fence arm were never measured on a set written at night, which is every set.
$shift = [IO.File]::ReadAllText('tooling/native/daytime-audio-legs.ps1')
$dropped = @($switches | Where-Object { ($byDesign -notcontains $_) -and ($shift -notmatch ("'-" + $_ + "'")) })
if ($dropped) { throw ('the second shift never asks for: ' + ($dropped -join ', ') + ' - the arms the suite skipped at night are exactly the ones it owes in the morning') }

# A table generator that does not parse produces no table at all, and every row in it silently disappears: on 2026-12-05 the
# uncommitted device-switch rows left acceptance-summary.ps1 with one unmatched parenthesis, which the chain running behind it
# would have met as "no record". Reading the file as text, as this test otherwise does, cannot see that.
foreach ($src in @('tooling/native/acceptance-summary.ps1', 'tooling/native/overnight-suite.ps1', 'tooling/native/daytime-audio-legs.ps1',
                   'tooling/native/daily-checks.ps1', 'tooling/native/fullscreen-leg.ps1', 'tooling/native/chain-after-write.ps1')) {
  try { $null = [scriptblock]::Create([IO.File]::ReadAllText($src)) }
  catch { throw ($src + ' no longer parses: ' + $_.Exception.Message.Split("`n")[0]) }
}

foreach ($row in @('the same churn with the glass effect on and off', 'backdrop-filter changes the pixels behind what asks for it',
                   'sound survives the real fullscreen churn', 'a silence after a fullscreen stop does not hold for the boot',
                   'the driver keeps feeding the speaker through the churn')) {
  if ($acc -notmatch [regex]::Escape($row)) { throw ('the acceptance table lost its row for: ' + $row) }
}
Write-Output ('checklist wired: ' + $switches.Count + ' daily switches asked for by the suite and by the second shift, both owner arms produced, five rows still in the table')
