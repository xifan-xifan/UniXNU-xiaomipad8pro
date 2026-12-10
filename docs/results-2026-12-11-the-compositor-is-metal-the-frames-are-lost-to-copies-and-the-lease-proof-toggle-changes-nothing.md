> Superseded on the same morning by docs/results-2026-12-11-the-lease-is-refused-before-the-dpu-ever-sees-it-and-the-copied-frames-are-not-the-ceiling.md:
> the measurements here stand, the causal claim does not - a later window copied every frame and fed the panel faster.

# The compositor is Metal, the frames are lost to copies, and the lease-proof toggle changes nothing (2026-12-11)

Measured on the running ul224-keeprace between 04:27 and 05:40, from the sysctl counters, the kernel log over ssh, and the
WindowServer sample, with no rebuilt image and no hand on the glass.

## 1. The compositor question, answered: it is not the software compositor

`docs/drivers/soft-metal.md:1` says WindowServer picks its compositor from the first Metal device's `-acceleratorPort`, and 0 means
`activate_compositor_sw`. This boot is past that: the sample taken during a running animation (`logs/ws-samples/ws-anim2.txt`, read
with the tree restored) goes

    update_display_callback -> CGXUpdateDisplay -> SLCADisplay::render_update
      -> CompositorMetal::CompositeLayersToDestination -> MetalCompositeLayers
        -> CARenderOGLRenderDisplayWithOptions -> CA::OGL::render

and `CA::OGL::MetalContext`, `CA::OGL::MetalSurface` and `MetalCompositeLayer` all appear in the file. So the compositor is the Metal
one, `gpu presenter offered=0` is not a compositor verdict, and the `CA::OGL::render_layers` / `ImagingNode::render` /
`LayerNode::apply` weights are the display-render path doing its rasterising on the CPU inside an accelerated compositor - the
deepest `LayerNode::apply` carries the samples as self time, with no Metal encoding anywhere under that recursion. That is a
different problem from "no hardware compositor", and `TASK.md` should not send the next reader down the old road.

The GPU is not idle either. Over a 25 s window with an animating page, `machdep.piano_gpu_busy` moved by +3,692 submits and
+7.65 s of busy time, while WindowServer held 39-65 % of a core and `kernel_task` 82-122 %. Something is submitting; the display
render is simply not what submits.

## 2. What actually costs the frames: the copy path, and `dpu-fence`

A page of 20 rectangles (`tooling/native/assets/anim-page.html`, new) in a maximised Safari window, with
`machdep.piano_dpu_direct_scanout` sampled before and after each 25 s stage. `hits` is a direct flip, `fallbacks` is a copied frame;
the three stages were proof 0, proof 1 (`sysctl machdep.piano_adreno_display_lease=1`), proof 0 again, in one boot:

| stage | hits | fallbacks | lease | dpu-fence | dpu-stale | frames/s |
|---|---|---|---|---|---|---|
| proof 0 | +103 | +787 | +239 | +456 | +92 | 35.6 |
| proof 1 | +156 | +604 | +6 | +593 | +4 | 30.4 |
| proof 0 again | +143 | +947 | +262 | +612 | +73 | 43.6 |

Three things follow. The panel is being fed 30-44 frames/s and about 85 % of those frames are copied by the CPU. The refusal that
tracks the copies is `dpu-fence` (1.5-1.6 k/h over these windows), not the lease: the proof toggle did exactly what it is built to
do to the lease term (239 to 6) and the frame rate did not move, so `lease-ab.ps1`'s two proofs are not where these frames go. And
the run-to-run spread of two identical proof-0 stages (35.6 against 43.6) says any single 25 s sample is worth about two frames per
second, so a fix has to be graded on a stage pair, not one.

Boot-wide the direct flipper refuses `dpu-fence` 11,954 times against 1,452 maps (`PianoDpu: flips: ... 1452 maps` in the same
kernel log), which places the refusal at `package/PianoDpu/DpuFlip.h:1702` - before the slot is mapped, so it is not the post-flush
producer verdict at :1783 (the one `the-producer-verdict-no-longer-closes-the-direct-route` fixed) and not the clean gate.

## 3. What `dpu-fence` at :1702 means, and the hypothesis worth a build

`DpuFlip.h:1702` is `if (!request.lease || !hw.surfaceDirectProducer(request)) return kPianoDpuFlipFence`, and
`surfaceDirectProducer` is `native_adreno_display_lease_current` ->
`NativeAdrenoDisplayLease::effective()` (`package/PianoA830/adreno830/NativeAdrenoPublish.cpp:2991`), which says no when the
request's `surface`/`memory`/`seed`/`producer` triple differs from what the lease was taken for, when the lease is retiring, or when
the display fence no longer covers the *leased* producer. The caller releases that lease and marks the job `stale`
(`package/NativeGopDisplay/NativeGopDisplay.cpp:4856`-`:4886`, "the checked revision changed after it left this worker") and then
copies. The shape therefore is a lease that was acquired ahead of the frame it is used for: the frame that reaches the flip carries
the previous frame's identity, and the flip is refused for an identity the request never had.

The build that tests this should not change a default. Add a name for which of `effective()`'s four conditions spoke - the repo's
existing habit is one `hw.note()` per kind, once - and have the refusal say whether the mismatch was surface, memory, producer or
retiring. With that named once on a live desktop, the fix is either to re-acquire for the request in front of the flip or to compare
the request's own producer against the current fence, and it will be one change instead of a guess.

## 4. One instrument to distrust until it is fixed

The periodic `PianoDpu: flips:` line's "copies at %llu us mean" and "CPU time saved" come from `st.copyUs`, and
`DpuFlip.h:1117` and `:1159` add `r.copyUs ? r.copyUs : 39000` - an assumed 39 ms whenever the caller reports nothing. The 31,495 us
mean quoted on this boot is therefore part measurement and part model, and the "CPU time saved ~424,488 ms" headline inherits that.
Anything that plans a copy-path optimisation around those numbers should ask for the measured half first.