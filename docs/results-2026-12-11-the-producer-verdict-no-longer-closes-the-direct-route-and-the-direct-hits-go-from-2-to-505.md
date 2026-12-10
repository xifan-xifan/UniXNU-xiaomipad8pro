# The producer verdict no longer closes the direct route: hits go from 2 to 505 in the same window

ul223 (2026-12-11 02:3x) lost the direct route inside three minutes and then refused everything: the summary read
`direct: asks 1878, off cfg 0 state 0 smmu 0 closed 197 (state ready, smmu 1, failed 0, holds 0)` while the display side
sat at `hits` 2 and `dpu-off` 1082. The close came from `bad == 8`: the producer check passed microseconds before the
flush, the flush latched the base, and the same check read 0 immediately after - the producer moving to its next buffer,
not the panel speaking. Four of those in a row hit `cfg.directReopens` and closed the route for the boot, so every frame
afterwards went the long way through the boot framebuffer.

`requestDirect()` now decides with what actually makes a latched frame ours - its backing and its seed, through
`hw.surfaceDirectCurrent(r, request.seed)` - and keeps the frame when both still match, counting it in
`directProducerRaces`. A producer that really has gone away (restart, dead lease) fails the current check as before and
holds and reverts exactly as before; the host cases in `tests/dpu_flip_host.cpp` cover both directions, and the reset and
restart legs now expect the kept base with the previous one unwired. Host tests: `PianoDpu B1b host tests: all passed`
on `mac-lan:~/Codex/tip-main` at `ce51d2a3`, and the full PianoDpu suite came back with the kext objects.

What the same two minutes on the tablet say, before and after:

| counter, first two minutes | ul223-offterms | ul224-keeprace |
| --- | --- | --- |
| `hits` | 2 | 505 |
| `fallbacks` | 2808 | 676 |
| `dpu-off` | 1082 | 48 |
| `dpu-plan` | 1213 | 66 |
| summary line | `closed 197 ... failed 1, holds 4` | `asks 1439, closed 48 ... failed 0, holds 0, kept producer races 124` |
| DPU flip stats | `latch mean 3866 us max 12901 us` | `latch mean 1046 us max 8336 us`, 103 flips in 60 s |

The image is `out/persistent/ul224-keeprace.img` (`b4a5c039e24ab2193ab50e95058cecda4a7cd068b60ade9ff0c7e8744ee570f7`, kc
`out/k27/kc-ul224.bin` `905b4e5c076a7994da7f30887c7b5d9c829451c36320f5840bcd19a630684dc8`), written 03:03:51 through the
fastboot door with `slot-retry-count:a 3` and `slot-successful:a yes` before and after, and `installed.json` now names it
because the fastboot path publishes the ledger itself.

What is left in the same lane: two closes in that boot, both `direct route closed by a shadow handoff that did not latch`
(`DpuFlip.h:1474`), each costing a 5000 ms cool-down and together the whole remaining `closed 48`; the route reopened by
itself both times (`reopened after 1 hold(s), 5074 ms` and `32854 ms on the boot framebuffer`). That is the next thing to
grade, and it needs its own evidence rather than another tolerance.

Tooling fix found on the way: `esp-write-round.ps1` handed the *image* to `publish-esp-ledger.py`, which expects the
build record, so the ledger publish died in `json.loads` on a FAT boot sector (0xeb at offset 0) and left
`installed.json` naming the previous ESP. It now passes `<name>.json` (`97eea945`).

Not yet graded on this build: the three cold legs (running as `ul224-cold1..3`), Android<->macOS rounds, the hard reset,
the pointer and touch round, audio, and full-screen video without churn. The kept-race count is a fact about this boot,
not a claim about the panel.
