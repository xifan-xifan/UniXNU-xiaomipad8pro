# A glass arm has to say it moved the panel, and a silence has to say whether it heals

The owner's pair of complaints, in their words: `bili切全屏的动画过程比较卡顿，切几次之后声音就消失了`, and `白色控件仍然是鼠标不指上去之前不显示，指上去之后会显示（我主观猜测跟玻璃特效有关系，关掉玻璃特效试试）`. This round changes no kext. It closes two ways of fooling ourselves and adds the one measurement that separates the two silences.

## 1. The boot-long mute theories have no support in any captured boot, and the owner's own words say the silence is not terminal

`rg -a -l "PianoAudio: live" logs` lists 20+ captured boots (ul46 through ul102 era). Across all of them there is no `live: speaker: STOPPED:` line and no `guard OFF` line - the two strings the driver prints when it takes a stream down and when it mutes for the rest of the boot (`AudioLive.c:1120`, `AudioLive.c:1843`). `docs/results-2026-12-04-this-unit-has-no-piano-audio-sleep-so-the-mute-latch-is-not-it-and-two-reads-are.md` already closed the sleep latch from the boot arguments (`piano-audio-sleep` absent, so `audio_live_sleep*` is never called). The charger-domain arm built today (`6c0536d0`, `piano-audio-guard-recover=N`, default off) has never been on the board, so its theory is not refuted - but nothing in the captured evidence points at it either.

The owner's later line decides the shape of the bug: `声音好了，但是切换全屏和切回的动画还是很卡`. A silence that ends by itself cannot be a latch, and `go_off` is terminal by construction (`l->off = 1`, `finish()` sets `l->finished = 1`, nothing in the tree clears either - `AudioLive.c:1842`, `:1834`). What separates the remaining explanations is a stopwatch, not another sysctl, so `tooling/native/fullscreen-audio-round.ps1` now carries one: after a stop record lands while the sample is still playing it watches the ledger for `-HealS` seconds (default 25) and prints one line -

    heal: healed in 9 s (a start record came after the stop without a reboot and nobody at the glass)
    heal: none in 25 s (speaker running with the sample still running)

`tooling/native/acceptance-summary.ps1` grades that line as the row `a silence after a fullscreen stop does not hold for the boot`: a heal is a pass with a note (the stream is coming back on its own and the bug is upstream of us), a held silence is a failure naming our side. The FAIL and PASS verdict lines of the round quote the heal too, so a log read on its own still says which silence it saw.

The restart itself is not a dead end and should not be "fixed": when a period with non-zero samples arrives while the speaker path is down, `audio_live_play` sets `sh->sound` and wakes the worker (`AudioLive.c:215-219`), and `spk_tick` starts the path from `LiveDown` on that flag (`AudioLive.c:1377`). So a page that keeps handing us real samples brings the sound back without the app restarting anything - which is exactly the shape of the owner's `声音好了`. A silence with the path down therefore means samples stopped arriving or arrived as zeros, and the round's existing ledger pair (a start after the stop or not) is what names that.

## 2. `backdrop-filter` had no effect on the panel, which is not the same as the layer surviving

`docs/results-2026-12-04-a-page-toggled-control-reaches-the-panel-at-the-alpha-it-asked-for-and-a-stop-before-the-harness-was-no-evidence.md` measured three staged controls in real fullscreen on this unit and found the one with `backdrop-filter: blur()` **pixel-identical** to the one without it, and read that as "the backdrop-filter layer was not dropped". Pixel-identical is the fingerprint of the blur changing nothing. On a bar whose only visible layer is a frosted band, that is what makes white glyphs sit on bright video with no contrast at all until the pointer forces an opaque hover state - the owner's sentence, word for word.

The owner's suggestion (turn the translucency off) is still open, and worth knowing plainly: none of the four legs that can answer it had ever run. `rg` over `logs/` for the glass logs finds nothing - `overlay-controls-check.ps1 -GlassOff`, `pulse-controls-check.ps1 -Glass`, `fullscreen-leg.ps1 -GlassAB` and `element-fullscreen-round.ps1 -GlassAB` were all built and left unrun while the board was unreachable.

## 3. The rule this adds: an arm that never landed is one setting measured twice

`defaults write com.apple.universalaccess reduceTransparency` changes what the preference says. Whether the process compositing the page ever looks at it again is a separate question, and an arm that never landed makes an A/B read as "the glass is not the cause" when it measured one setting twice. That is the ul49 failure again (a boot argument that reached the kext but was overwritten before the counter was read), so the answer is the same shape: make the arm prove it moved something.

`tooling/native/glass-arm.ps1` (new) is the shared arm: read the preference, write it and nudge cfprefsd clients with `defaults notify`, put the old value back on every way out, and judge the landing from the panel - `GlassPixelDiff` runs `img-diff-bbox.ps1` over the two frames and `GlassLandingLine` turns that into

    glass arm landed: 3118 sampled pixels differ between the arms (4320x2880 changed=3118 bbox=...)
    glass arm did not land: nothing on the panel moved, so these two arms measured the same setting (pref unset -> 1, 0 sampled pixels differ (...))

Two frames that match pixel for pixel can only mean the flip never reached the compositor, so it is a dud; a pair that differs is reported as evidence, not as proof, because two runs of a video page can differ for other reasons. `fullscreen-leg.ps1 -GlassAB` now takes the pair across its two arms (the parent diffs `*-glasson-fs-fullscreen.png` against `*-glassoff-fs-fullscreen.png` and quotes each arm's own preference line); `overlay-controls-check.ps1` takes the pair inside one run, because that leg is the one that grades the bar. `acceptance-summary.ps1` counts `glass arm did not land` as **missing** rather than evidence, so a dud pair cannot quietly become a conclusion.

Host side: `tooling/native/tests/test-glass-arm.ps1` (new) pins the shared strings across the four files and runs the verdict on frames it draws itself - identical frames must read as a dud pair, a moved row must read as landed, and a missing frame must not read as a clean verdict. It passes, as do `test-flip-arm.ps1` and `test-acceptance-verdict.ps1`, and `acceptance-summary.ps1 -Prefix ul102acc` still builds its table (now 39 rows, the two new ones reading `missing`).

**Built, to be run:** none of this has been on the tablet. As of 20:2x the board answers ping at 192.168.31.98 and the kernel is still printing its heartbeats on COM5 (last capture 20:03:18, uptime 27,902 s of one boot), port 2222 is closed, `fastboot` and `adb` are empty, and the console monitor does not answer `uptime` - the parked state that `docs/results-2026-12-04-the-console-monitor-goes-silent-in-the-parked-restart-so-the-unattended-door-needs-the-power-key.md` describes. The USB network function enumerates (USB\VID_1209&PID_0001&MI_06, link up) with the host self-assigned at 169.254.142.124, which is what the pair looks like when the tablet's userspace is gone: the ping answers because the stack is up, and nothing answers the rest.


## 3. A live reading, 20:35, from the boot the owner was watching

The kernel answers on COM5 while its userspace is gone, and one of its heartbeats is PianoPower's DSP line, which carries the three numbers the guard reads. Eight hours into this boot, with the panel on a bilibili session earlier in it:

    PianoPower: [29851s] adsp: stage 20 (a channel up), slave-kernel 6, 0 fatal, 167789 doorbells, GLINK 395402 in 395274 out, channels 0x7, ..., link generation 0, quiet 0, client ports 0
    PianoPower: [29851s] diag board: ... charger_pd up (generation 1)

link generation 0, quiet 0,   fatal and a charger domain that never changed generation is the guard's own input saying nothing ever happened to it in this boot. That does not grade the dropout - nothing was playing when the line was read - but it removes the excuse of guessing: the heal stopwatch (heal:) and the arm that has to prove it landed are what this file asks for, not another theory about go_off.
