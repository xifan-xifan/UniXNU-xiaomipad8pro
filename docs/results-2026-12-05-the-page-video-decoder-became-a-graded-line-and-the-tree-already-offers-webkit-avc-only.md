# The page's video decoder is now a graded line, and the code already says why a web page lands on the software one

Not measured on the board yet: this is read out of the tree and wired into the rounds, `built, to be run`.

`package/PianoVideo/vt/PianoVideoVTHost.cpp:732-737` (LT-B5) offers a client whose process name starts with
`com.apple.WebKit` the AVC entry only, and skips `inventoryEntry(..., true)` - the HEVC one - for it, because the entry HEVC
video tool is `runtime-unqualified` (`capabilities` prints `HEVC-admission-level120 geometry1920x1080 runtime-unqualified 1`,
line 755). The comment in that function states the consequence plainly: with our entry HEVC tool the GPU process would pick
every HEVC stream and "has no in-process fallback when the native envelope (1080p) declines", so HEVC is left to
`VTDecoderXPCService`, i.e. software. `PianoVideoVT V9d: HEVC decline ... status -12910` (line 680) is what a declined stream
prints, and nothing in `tooling/native/` read either line - so a page that looks smooth in AVC and stutters in HEVC was
indistinguishable from a display-path problem.

What this changes:

- `tooling/native/video-path.ps1` grades the two lines into one verdict (`software fallback` / `native AVC` / `no video-tool
  line`), and `Grade-VideoRow` reads that verdict back out of a round's log for the table.
- `element-fullscreen-round.ps1` notes where the console capture stood before the presses and writes one
  `video codec path:` line for that window, so the churn and the decoder are quoted in the same record.
- `acceptance-summary.ps1` carries `the page video is decoded natively, not by the software decoder`; a decline in the round
  is FAIL, a granted AVC inventory with no decline is PASS, and no line is `missing` rather than a pass.
- `tests/test-video-path.ps1` (11 checks, green on this host) pins both verdicts, both empty cases and the trap that the
  pass sentence contains the word the failure is searched for.
