# Two named arguments so a round can ask for the qualification, and what that question does not move

Host checks green on the Mac at 08:2x, nothing run on the board: `built, to be run`.

The choppiness report of 2026-12-05 has a decoder side to it, described in
`results-2026-12-05-the-page-video-decoder-became-a-graded-line-and-the-tree-already-offers-webkit-avc-only.md`: LT-B5 offers
a WebKit GPU process AVC only, and the native envelope ends at HEVC level 4.0 (`PianoVideoCodec.h:10`, `kHevcMaxLevel = 120`)
which is 1080p at about 30 fps, so 1080p60 (level 4.1, 123) is declined as firmly as 4K was. Both routes leave a web page on
`VTDecoderXPCService`. Asking for the qualification needed two switches, and they are named rather than assumed:

- `piano-hevc-webkit=1` offers the HEVC inventory entry and the HEVC `dcap` to a `com.apple.WebKit` process as well. Default
  off: with the argument absent the answer to Safari is letter-for-letter LT-B5's, and the `dcap` line still prints
  `runtime-unqualified`.
- `piano-hevc-max-level=N` moves the *level* half of the native envelope. It goes in one holder
  (`codec::hevcLevelOverride()`) read by `nativeAdmitted` at every site, because an inventory that admits where the session
  reopen declines is a stream that dies after a hardware lease. The geometry half does not move: 1920x1080 coded 1088 stays.

`package/PianoVideo/tests/vt_contract_host.cpp` now pins exactly that boundary: a 1920x1080 level-123 fixture is declined at
the default cap, accepted with the cap named, and 4K at level 120 is still declined with `hevc-native-envelope` while the cap
is raised; clearing the holder restores the default. `run-bringup-host.sh` on the Mac: `exit=0`, and its full log is
byte-identical to the unpatched baseline log (`logs/bringup-baseline.log` against `logs/bringup-hevc-knob3.log`) - the two
`FAIL truncated` / `FAIL wrong-size` lines belong to the encoder-fixture harness and are present in both, whose own verdict
is the `enc_stream_check self-test: PASS` beneath them.

Not decided here: whether the A830 video core holds 1080p60 Main10 without dropped frames, which is a board measurement. The
first collection to carry these arguments should be the one *after* `ul122`, so the `video codec path:` row is measured
against the installed behaviour before anything about it is changed.
