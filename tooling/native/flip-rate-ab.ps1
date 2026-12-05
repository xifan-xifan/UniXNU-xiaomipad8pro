# One verdict about which presentation path keeps its frames, shared by the round that measures it and the table that grades it.
#
# Why this exists as its own file: the switch is a runtime sysctl, not an image. `machdep.native_gop_flip_lossless`
# (docs/results-2026-12-04-flip-mode-already-counts-the-thing-the-owner-describes-and-one-sysctl-separates-it-from-the-copier.md)
# moves WindowServer's '&BGA' frames between the DPU flip and the copier while the board is running, so the two arms share
# the boot, the page, the player state and the clock and nothing has to be rebuilt. The correctness of both arms is already
# graded (`the page raises its own bar on the panel, flipped and copied`); what nothing said yet is which of the two costs
# the frames the owner feels as choppiness, and that is the only question this file answers.

function Grade-FlipRate($flipWorst, $copierWorst, [int]$tolerance = 1) {
  if ($null -eq $flipWorst -or $null -eq $copierWorst) {
    return [pscustomobject]@{ Verdict = 'missing'
      Line = ('flip-lossless A/B (rate): verdict: missing - an arm never reported a worst second (flip=' + $flipWorst +
              ', copier=' + $copierWorst + '), which is the shape a boot without the OID leaves') }
  }
  $f = [int]$flipWorst; $c = [int]$copierWorst
  $head = ('flip-lossless A/B (rate): flip worst ' + $f + ' in a second, copier worst ' + $c + '; ')
  if ($c -gt $f + $tolerance) {
    return [pscustomobject]@{ Verdict = 'FAIL'
      Line = ($head + 'verdict: FAIL - the copier hands the panel more frames in the worst second, so the boot line''s' +
              ' native-gop-display-flip-lossless=1 is the slower of the two paths for this churn') }
  }
  return [pscustomobject]@{ Verdict = 'PASS'
    Line = ($head + 'verdict: PASS - the flip path is not the slower arm (within ' + $tolerance + ' frame(s) of the copier)') }
}

function Read-FlipArmWorst([string]$text) {
  # The arm's number lives in the sentence the owner reads, so the parent reads the same sentence instead of a second
  # machine format that could drift from it. A boot whose OID refused the write leaves the sentence out: null, and
  # Grade-FlipRate calls that missing rather than comparing one arm against a zero it never measured.
  $m = [regex]::Matches($text, 'worst one-second presentation count (\d+)')
  if (-not $m.Count) { return $null }
  return [int]$m[$m.Count - 1].Groups[1].Value
}

function Read-FlipArmPresses([string]$text) {
  # An arm whose presses never reached the page measured a static window, and two static windows tie - a tie is a PASS here,
  # so the count of presses that actually changed Safari's chrome (topband-diff's "chrome changed:") decides whether the two
  # numbers mean anything at all.
  $moved = 0
  foreach ($h in [regex]::Matches($text, 'chrome changed: (\w+)')) {
    $v = $h.Groups[1].Value.ToLower()
    if ($v -ne 'no' -and $v -ne 'false' -and $v -ne 'unreadable') { $moved++ }
  }
  return $moved
}

function Grade-FlipRow([string]$lastLine) {
  if (-not $lastLine) { return 'missing' }
  if ($lastLine -match 'verdict: PASS') { return 'PASS' }
  if ($lastLine -match 'verdict: FAIL') { return 'FAIL' }
  return 'missing'
}
