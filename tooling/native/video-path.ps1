# One verdict line about which decoder a page's video is actually on, shared by every round that presses a player.
#
# Why this needs a line at all: `package/PianoVideo/vt/PianoVideoVTHost.cpp:732-737` (LT-B5) offers a WebKit client AVC only,
# because the entry HEVC video tool is runtime-unqualified. So Safari takes HEVC on the software path through
# VTDecoderXPCService, and a page that picks HEVC for a smooth-looking stream gets a decoder that cannot keep up with a
# fullscreen transition. The kernel already says so - `PianoVideoVT V9d: HEVC decline ... size WxH ... status -12910` at
# `PianoVideoVTHost.cpp:680` and `PianoVideoVT V9: inventory version6 avc1...` at line 746 - and nothing read either line.
# The owner's report of 2026-12-05 (choppy element-fullscreen churn on bilibili, then a silence) is graded from those two
# instead of remembered.

function Grade-VideoPath([string[]]$consoleLines) {
  $decline = @($consoleLines | Where-Object { $_ -match 'PianoVideoVT V9d: HEVC decline' })
  $grant = @($consoleLines | Where-Object { $_ -match 'PianoVideoVT V9: inventory version6 avc1' })
  if ($decline.Count) {
    $size = ''
    if ($decline[0] -match 'size (\d+)x(\d+)') { $size = $Matches[1] + 'x' + $Matches[2] }
    $n = 0
    if ($decline[0] -match 'status (-?\d+)') { $n = $Matches[1] }
    return [pscustomobject]@{ Verdict = 'FAIL'; State = 'software fallback'
      Line = ('video codec path: ' + $decline.Count + ' HEVC decline(s) in this round' + $(if ($size) { ', first at ' + $size }) +
              $(if ($n) { ', status ' + $n }) + ' - a declined stream leaves WebKit no in-process fallback (LT-B5), so the page decodes in VTDecoderXPCService') }
  }
  if ($grant.Count) {
    return [pscustomobject]@{ Verdict = 'PASS'; State = 'native AVC'
      Line = ('video codec path: native AVC inventory granted, no HEVC decline this round (' + $grant.Count + ' inventory line(s))') }
  }
  return [pscustomobject]@{ Verdict = 'missing'; State = 'no video-tool line'
    Line = 'video codec path: no PianoVideoVT line in the captured console, so this round cannot say which decoder the page used (is tooling/native/capture-com.ps1 -Resident running?)' }
}

# The same words read back out of a round's log, because the acceptance table grades the line the round wrote rather than
# re-running the parser: a round that never reached the console has to read as missing, not as a pass.
function Grade-VideoRow([string]$lastLine) {
  if (-not $lastLine) { return 'missing' }
  # The pass wording first, because the failure sentence quotes the word the pass line also carries: the native round says
  # "no HEVC decline this round", and a table that scanned for the word first would call a passing round a failure.
  if ($lastLine -match 'native AVC inventory granted') { return 'PASS' }
  if ($lastLine -match 'HEVC decline') { return 'FAIL' }
  return 'missing'
}
