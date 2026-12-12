# 2026-12-12 a drawable five times smaller presents no slower: a present costs a round trip, not a copy

If the ~37 Hz ceiling were the driver composing bytes for the panel, shrinking what has to be composed would lift it. It does not.
This is the leg that closes that branch, and it needed a probe change to ask the question at all.

## 1 The probe can now animate a small window

`tooling/native/piano-frametime/piano-frametime.m` grew `--width 240..3200` and `--height 180..2136`, which place a centred window of
that content size instead of the three-quarters-of-the-screen window it has always made (`9f507c6b`). The report's own `drawable`
section records what the window became, so a band is graded on the measured size rather than the requested one - the panel is a 2x
display, so a 480x320 point window is a 960x640 pixel drawable.
Built on `mac-lan:~/Codex/tip-main` at that head: `make` clean under `-Wall -Wextra -Werror`, `make test` rc=0 (stats, ring,
display-evidence host tests). The binary is `out/piano-frametime/piano-frametime`,
`4209f153f27290f30239a8b93937a76e74001585cca08b29ea797b8965ed1c0b`, installed on the unit as `/Users/Shared/piano-frametime` with the
previous one kept beside it as `piano-frametime-full` and the full-screen `run.sh` kept as `/Users/Shared/p17/run.sh.full`.

A warning worth keeping: the first attempt produced three reports of 6 bytes each, because a binary copied in with `scp` is not
executable and the agent's `exec` failed with `Permission denied`. The band tool wrote the word `empty` where a report should be and
refused to score those runs, which is the correct outcome - a band whose json is smaller than a kilobyte is a failed run, not a slow
desktop. `chmod 755` and the leg ran.

## 2 Nine runs, three sizes, one band

All nine ran with the GPU voting 160 MHz and `why=demand`, so they are one band by the rule in
[the defer file](results-2026-12-12-defer-is-not-the-present-pacer-and-the-dpu-latches-120hz-while-the-link-sits-at-37hz.md), and all
nine are on the installed control set (`ul245-control.img`, boot `1797051529`).

| leg | drawable | megapixels | submissions per 60 s | client link | panel latches |
| --- | --- | --- | --- | --- | --- |
| full screen (the standing harness) | 2400x1436 | 3.45 | 2322 / 2211 / 2180 | 38.72 / 36.86 / 36.34 Hz | 37.19 / 35.42 / 35.01 Hz |
| `--width 900 --height 600` | 1800x1200 | 2.16 | 1884 / 1819 / 1804 | 31.41 / 30.32 / 30.07 Hz | 17.65 / 16.05 / 15.61 Hz |
| `--width 480 --height 320` | 960x640 | 0.61 | 2040 / 1791 / 1829 | 34.00 / 29.86 / 30.48 Hz | 21.19 / 14.99 / 16.07 Hz |

Five and a half times fewer pixels per frame, and the submission rate is 17% *lower* than the full-screen set, not higher; the link
column follows the submissions, as it always has on this board. The pixel count of a present is therefore not what the ~30 ms per
present is spent on. Whatever it is, it is paid per present - which puts it in the swap's bookkeeping and the time until the driver
reports a swap done, the path the earlier files circle around and have not measured frame by frame.

The panel-latch column is not the pacer here and moves with the leg for a different reason: with a small window there is simply less
of the screen to change, and an idle desktop with no probe latches about once a minute. It is reported because the harness reports it,
and it is the column that dropped hardest under the release-buffer callback - see section 2 of the A/B file for that pair.

## 3 What this file does not claim

Nothing here prices the round trip directly; it removes a candidate. The next measurement is per-swap, from the request to the moment
`notify_swap_done_gated` runs for that swap, and the 11.2/s of no-surface `toBoot` requests beside it. No leg of this file was run
with a fullscreen transition, a Bilibili clip or sound, and the small-window numbers say nothing about how the desktop looks - the
probe's window was centred and unobserved while they ran.
