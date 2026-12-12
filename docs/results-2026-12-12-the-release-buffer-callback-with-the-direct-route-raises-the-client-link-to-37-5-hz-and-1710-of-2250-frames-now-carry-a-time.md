# 2026-12-12 the release-buffer callback with the direct route: the client link moves 33.0 -> 37.5 Hz and 1710 of 2250 frames now carry a time

`ul244-relbuf.img` (`03e44c34...`, built from `05f30aa0` on `mac-lan:~/Codex/tip-main` by `~/Codex/ul244-relbuf-all.sh`, written
10:36-10:44, first boot `1797043509`) is `ul243-vbl` plus the opt-in word `native-gop-relbuf-direct=1` from
`docs/results-2026-12-12-windowserver-asks-for-the-release-buffer-callback-on-every-boot-and-is-refused.md`. It is the installed set.

## The capability and the refusal both changed

- `ioreg -rc NativeGopDisplay` answers `SupportRelbufInfoCb` (it was absent on every set before this one).
- `log show --last 35m --predicate "eventMessage CONTAINS \"relbuf info\""` counts **zero** failures, where the earlier boots logged
  `WindowServer ... Display 1 relbuf info notification enable failed: 0xe00002c7` next to the driver's own refusal.

## One 60 s run at 60 fps, same harness as the baseline (`.shots/ft/ft-ul244-relbuf.json`, 352,557 bytes)

| | ul243 (capability refused) | ul244 (capability published) |
| --- | --- | --- |
| submitted / GPU completed / errors | 1981 / 1981 / 0 | 2250 / 2250 / 0 |
| display-link callbacks | 1982 | 2251 |
| client link-target cadence | 33.02 Hz | **37.53 Hz** |
| intervals that missed a vsync | 1619 | 1327 |
| completions with `presentedTime = 0` | 1981 of 1981 | **540 of 2250** |
| client-side presented cadence | none measurable | 28.61 Hz, interval p50 16.667 ms (the 60 Hz grid, every other vsync) |
| panel latch cadence | 23.24 Hz | **28.61 Hz** |

So the driver's per-swap latch, once it rides the release-buffer callback, reaches the drawable: a client that had never seen a
presentation time on this machine now sees one on three frames out of four, its link leaves 33 Hz, and the panel latches 23% more new
surfaces a second. Nothing on the Metal side changed (1981 -> 2250 submissions of the same work, still zero GPU errors, still one
callback per submission), which is what says the change is on the present side and not a different test.

## Not a win yet, three things to check before it is called a fix

1. 540 of 2250 frames still report nothing. Those are the swaps the driver deliberately leaves unstamped - `notify_swap_done_gated`
   returns `kIOReturnNotReady` when a swap was not flipped (copied, re-shown, undrawn) rather than inventing a time - so the count
   should be read against the flip/copy split of the same window, not against 100%.
2. The link is at 37.5 Hz, not the 60 that was asked for and not the panel's 120. `defer` cannot be lowered to test the 11.5 ms
   completion wait: `gopframeinfo::enabled` requires `fDefer == kDeferAlways` (`GopFrameInfo.h:40`), so `defer=0/1` would take frame
   info and this callback away with it. The next lever is the phase the reported time carries
   (`native-gop-display-frame-info-phase-us`, default 500, range -4000..4000), now that the time is actually consumed.
3. The `!fDirectEnabled` guard was written for a reason nobody recorded, and it is now bypassed by an opt-in word. This run is 60 s of
   continuous presentation with no GPU errors, no WindowServer report in `DiagnosticReports`, and a read-back desktop capture
   (`shot: source=flip ... allzero=0`); that is not yet the daily checklist. The fullscreen legs, the Bilibili fullscreen in/out that
   the owner reported as ?, and the visual check of the panel are still to be run on this set before the word is made a default.
