# The defer arm did not fail to land: flip mode picks the completion rule whatever the argument says

Two things about the display driver came out of reading `fDefer` on 2026-12-04, and the first one retires a conclusion this
project has been carrying since `ul49-defer0`.

## 1. `native-gop-display-defer=0` was parsed; flip mode overwrote it

`artifacts/ARTIFACTS.md` says of `ul49-defer0.img` that the argument "did not reach the driver" because the driver still logged
`native-gop-display-defer=2`. The line that logged it is the deferred-swap statistic (`NativeGopDisplay.cpp:1495`,
`... (native-gop-display-defer=%u) ...`), and it prints `fDefer` after every override, not the parsed argument. The override is
three lines above the flip-mode banner: when flip mode is on (`piano-dpu=2` with `piano-dpu-flip>=4`, which the installed set
carries), `NativeGopDisplay.cpp:1032` assigns `fDefer = gopcompose::kDeferAlways` whatever `PE_parse_boot_argn` produced at
`:905`. A swap in flip mode completing at once would report a frame as presented before PianoDpu has it on the panel, so the
override is deliberate; what was wrong was reading the statistic as proof the argument was lost.

The consequence is the useful one: an argument that travels in the ADT tail does reach a kext wrapper (see
[boot-args-length.md](boot-args-length.md) on the 0066 merge and `PE_boot_args()`), so a display knob is A/B-able without a
rebuild - as long as something downstream is not free to overwrite it. Before scoring an arm, ask what the driver would print
for the *rule*, not for the *number*.

## 2. The untested rule behind "invisible until hovered" is damage recomposition, and it now has an arm

The owner's white controls (`volume`, `settings`, `fullscreen`, `wide`) reach the panel only once the pointer is on them.
[the page asks for 0.8 white](results-2026-12-04-the-page-asks-for-0-8-white-with-no-backdrop-filter-and-our-own-mute-latch-never-lets-go.md)
established what the page demands (`opacity: 1`, `rgba(255,255,255,0.8)` text, opaque white SVG fill, `backdrop-filter: none`
on the bar, the mask and every button), which is why the system's glass is not the page's fix. Two arms can already see the two
suspects that file names: the alpha exponent (`tooling/native/pulse-controls-check.ps1 -Ramp`) and a layer covering the bar (the
element round's chrome-band diff).

Neither arm can see the third. Damage copies have been the default since 2026-11-12 (`NativeGopDisplay.cpp:960`,
`native-gop-display-damage=0` brings whole-frame copies back): a fence-covered frame naming its dirty region recomposes only that
region plus the cursor's. A control that the page painted into a region our damage list never carried would be exactly as the
owner describes - not dim, not covered, simply never written - and moving the pointer forces a swap whose region does include it.
The same rule is a candidate for the flicker seen while dragging the pointer, which is a stream of partial recompositions.

`ul108-damage0.img` is that arm: the injection set's arguments plus `native-gop-display-damage=0`, built on
`mac-lan:~/Codex/upstream-tip` with

    PIANO_UNIT_PROFILE=out/unit-profile/piano-7ccdd855-shim.json python3 tooling/k273/build-k273-esp.py \
      --base out/persistent/ul105-restartwdt.json --entry macos --name ul108-damage0 --root-part linux_rootfs \
      --kc out/k27/kc-k27-native.bin --adt out/adt/piano-k27-ul96identity.adt \
      --arg piano-touch-inject=1 --arg native-gop-display-damage=0 \
      --expect-seed b2583ea517732505 --expect-store-lba 117735999 --expect-store-part linux_data

which grew the `/chosen` tail from 962 B to 1011 B and left the 700-byte macOS boot line and the kernel collection
(`935c0ea8...`, k27 0082) byte for byte as the installed candidate has them. `tooling/native/chain-damage-ab.ps1` runs the arm
after the injection round and demands the driver's own rule line (`damage copies off (native-gop-display-damage=0)`,
`NativeGopDisplay.cpp:1063`) before it times anything, which is section 1 written as a guard.

Nothing in this file was measured on the unit: the board is parked in a boot whose userspace answer channels are dead, and the
one action that frees it is a long press of the power key. What the run has to show, in order: the driver's rule line for the
arm, the control glyph row arriving at the panel with the pointer parked away from the bar (`damage: FAIL` versus `bars:` naming
the icon row), and whether the sound still answers after the same number of fullscreen transitions on both arms.

## 4. Correction, same evening: the arm image is `ul109-damage0`, because `damage=0` silently moves another knob

`native-gop-display-vbl` defaults to `fDamageMode ? 2 : 1` (`NativeGopDisplay.cpp:972`), so asking for whole-frame copies also switched off the
VBL tick's idle stop (`fVblIdleStop`, `:977`) - two variables at once, on the very arm meant to price the jank. The replacement set pins
`native-gop-display-vbl=2` next to `native-gop-display-damage=0`, which leaves recomposition as the only difference from the injection set.
`ul108-damage0` was never flashed and is withdrawn; see `artifacts/ARTIFACTS.md` for `ul109-damage0.img` `9b22e90c...`.
