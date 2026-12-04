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

## 3. A live reading, 20:35, from the boot the owner was watching

The kernel answers on COM5 while its userspace is gone, and one of its heartbeats is PianoPower's DSP line, which carries
the numbers the guard reads. Eight hours into this boot - the same boot the owner watched a bilibili session in:

    PianoPower: [29851s] adsp: stage 20 (a channel up), slave-kernel 6, 0 fatal, 167789 doorbells, GLINK 395402 in 395274 out,
    channels 0x7, ..., link generation 0, quiet 0, client ports 0
    PianoPower: [29851s] diag board: ... charger_pd up (generation 1)

`link generation 0`, `quiet 0`, `0 fatal`, and a charger domain that never changed generation: the guard's own inputs saying
nothing ever happened to it. That does not grade the dropout - nothing was playing at the moment of the reading - but it
closes the guesswork. What this file asks for is the heal stopwatch (`heal:`) and an arm that has to prove it landed, not
another theory about `go_off`.


## 4. The instrument the glass question actually needed: does `backdrop-filter` change anything behind the element?

The fixture of 2026-12-04 asked whether a layer *involving* a backdrop-filter reaches the panel, and it does - at 75 % opacity,
which is why its fill is easy to find and its frost is impossible to see. What the owner's bar needs is the frost itself: a
`backdrop-filter` band is the only thing separating white glyphs from bright video. So the repro page gained a pair that
answers that question alone, and the reference frame to judge it against:

    ?thin=1     #t1 - rgba(0,120,255,.25) over the clip, no filter   (a tint scales the video and keeps its detail)
                #t2 - the same tint 90 px lower with backdrop-filter: blur(16px) asked
    ?bars=0     every fixture layer hidden, leaving the paused clip: the reference frame, same instant

`tooling/native/backdrop-pixels.py` finds the two bands by how much they moved the reference (a tint takes a quarter of the red
and adds blue, which reads the same whatever the clip shows), then for each band compares the edge energy inside it with the
edge energy of the same rectangle in the unfiltered frame. A plain tint keeps roughly `(1-alpha)` of it; a blur that works keeps
far less. The ratio of the two ratios needs no knowledge of the alpha, the clip, or the panel scale, and it prints one line:

    backdrop boxes: plain tint at ... kept 0.7xx of the frame's edge energy, blur asked at ... kept 0.0xx; blur/plain = 0.0x
    backdrop: PASS - the blur smoothed the backdrop ...        or
    backdrop: FAIL - the box that asked for blur kept the same share of the clip's detail as the plain tint ...

`tooling/native/overlay-controls-check.ps1 -Backdrop` takes the two shots and runs it; the table asks
`backdrop-filter changes the pixels behind what asks for it`, and `FAIL` there is the mechanism behind the owner's sentence
rather than another reading of identical pixels. `tooling/native/tests/test-backdrop-pixels.py` draws the frames itself: a real
blur must read as PASS, the same pair with the blur removed must read as FAIL, and a flat reference, a single band, or two
differently sized shots must stop the reading instead of producing a number. All four host suites pass
(`test-backdrop-pixels`, `test-glass-arm`, `test-flip-arm`, `test-acceptance-verdict`).

**Built, to be run:** the pair has not been on the panel. Nothing here needs a new image - `?thin=1` is a page parameter and
Reduce Transparency is a preference - so the first round after the board comes back can grade both, before any further
flashing.
