# The lease gate refused the compression the layout gate had just armed, which is why 1333 acquired bases all came back as format

Two measurements taken on the live desktop say the direct path's refusal is one argument, not a policy.

## The base, named

`logs/usb-console/resident/com-1209-1138.log:4399`, dumped from the kernel ring without a rebuild
(`tooling/native/piano-console.ps1 -Port COM5 -Line log -NoReply`):

    NativeGopDisplay: a frame surface 3200x2136 format 0x26424741 row 3200 offset 0 (memory 27983872 bytes) is not read

`0x26424741` is the four character constant `'&BGA'` (`gopcompose::kFormatBGRALossless`), the panel size, and the line
comes from `openSource`'s last guard (`NativeGopDisplay.cpp:5764`), which reads the top level row bytes for a planar
surface because `fDirectEnabled` made `ioSurfaceLinear(surface, planes)` false first. The same surfaces are being shown
all day: the pointer round below counted `22280 swaps flipped ... 22280 '&BGA' plane 0` against `12 copied`.

## The two gates disagreed with each other

The layout gate reads the armed compression type, the lease gate did not:

    NativeGopDisplay.cpp:4783  ioSurfaceLinear(base, 1, gDirectCompression)   // the arm from native-gop-direct-compression=N
    NativeGopDisplay.cpp:4832  if (acquired && !ioSurfaceLinear(base, s.planes)) s.layout = Layout::unknown;

A base whose compression is the armed type therefore becomes `Layout::linear` at 4783 and is turned back to
`Layout::unknown` at 4832, inside the same job, after the lease has already been acquired. `validatePixels`
(`GopDirectScanout.h:127`) answers that with `Reason::format`, so the counters must read format on top of acquired - and
they do. `ul199-directcomp` at 12:38, booted 12:20:33:

    machdep.piano_dpu_direct_scanout    hits=0 fallbacks=16306 format=16076 lease=193 cursor=36
                                        layout-miss-plane-size=0 layout-miss-format=0 layout-miss-allocation=0
    machdep.piano_adreno_display_lease_terms  acquired=15111 req-no-seed=15304 (every other term 0)

`layout-miss-*` at zero is the same fact from the other side: the layout gate let everything through.

Fix: `7bc54f15` passes `gDirectCompression` at 4832 so the two gates hold one policy. `built, to be run:` until ul200
answers on the panel - the host side is green (`package/NativeGopDisplay/tests/test_gop_{cursor_path,fence_wait,
gpu_wiring,initial_start,swap_wait,vblank_dispatch}.py` pass on `mac-lan`, `check-args-defaults.py` reports 0 failed).

## The pointer round on this boot

`tooling/native/cursor-plane-round.ps1 -Tag lag-a -Moves 6 -Steps 16 -Port COM7`, 12:46:24 to 12:47:46:

    before  plane_moves=0   hits=0 fallbacks=20393-swaps  refusals=direct=1,route-bonded=12
    after   plane_moves=168 hits=0 fallbacks=22527        quiet-overlay-damage=220 quiet-glyph-off-stage=14
    VERDICT: PARTIAL - the plane latches but direct scanout still takes no base

So the DPU cursor plane does move when the pointer moves (the `moves=0` read at 12:38 was an untouched desktop, not a
refusal), and it does not help: 1887 swaps went with 168 plane moves, which is this morning's `60 to 82 swaps` per drag
in another form. The quiet cursor is refused by `QuietMiss::overlayDamage` (`GopDirectScanout.h:218`) - the compositor
redraws the overlay for the glyph - so even with a base taken, the drag keeps costing a swap until that term is settled.
This does not yet say WindowServer can be made to stop compositing the cursor; it says the driver's quiet path is the
next wall after this one.

## Two tooling facts worth keeping

- `IOSurfaceLookup` from a root ssh session finds nothing on this panel: 0 surfaces over ids 1..200000 in 3.5 s. A
  user-space surface dumper is a dead end here, so the base's tuple has to come from the kernel's own counters
  (ul200's `fmt-miss-*` and `layout-last`) or from this log line. The probe written to test this was not kept.
- `scp` to the tablet closes the connection, so a binary goes over as gzip + base64 in the ssh argument, the way
  `metal-bundle-swap.ps1` already sends a script: 35648 bytes became 4516, ran as `/var/tmp/psprobe`.

## Confirmed on hardware at 13:23, and the refusal moved

`ul200-directcomp` (KC `224da058`, ESP `783ce65b`, written through the Android door at 13:11-13:22 with no hand, HyperOS
reading `OS3.0.309.0.WPYCNXM` on the way) booted at 13:19 and answers:

    hits=0 fallbacks=4501 format=0 fmt-miss-layout=0 fmt-miss-bytes-per-element=0 fmt-miss-fourcc=0 layout-miss-*=0
    machdep.piano_adreno_display_lease_terms: acquired=2837 req-no-seed=3170 ring-not-drained=333 (every other term 0)
    dpu-plan=2754

`format` went from 16076 to zero, so the diagnosis above is the whole of that term: one argument at `:4832`. The direct
path now validates the compressed base, takes the lease, and reaches PianoDpu with `Reason::none` - and PianoDpu's
`requestDirect()` answers `kPianoDpuFlipPlan` (DpuFlip.h:1566 or :1571, "unqualified crossbar or slot move") for every
one of the 2754, so `hits` stays 0 for a reason that is no longer this file's subject.

Two reads from this boot that shape the next one:

- `sysctl machdep.native-gop-display-cursor-plane=0` plus a pointer round (`logs/ul200-off-*`) moved nothing: `dpu-plan`
  stayed 5069 and `lease` stayed 336, i.e. the direct attempts stop when the cursor plane is off, so the base path and the
  cursor plane are coupled upstream of `requestDirect`.
- The DPU's own quiet term (`DpuFlip.h:1565`: the glyph latched on the cursor stage and nothing staged) is not the
  client's (`NativeGopDisplay.cpp:4767`), and the two cannot be compared from the counters. `ab3c4721` therefore notes
  the first refusal of each kind with its `active / changed / cursor-quiet` inputs; `ul201` carries it. Host side:
  `tooling/k27/build-native-piano-dpu.sh` (2777 + 31 checks, 7 objects) and `check-args-defaults.py` (0 failed).
