# The window server survives the churn on the guarded bridge, and the refresh contract reaches the family at 120 Hz

Round: 2026-12-08 21:36-22:31, on the unit (7ccdd855), ESP line ul185-nogl -> ul187-metal -> ul188-contract120, build host `mac-lan`.

## 1. What shipped, and what it is worth

| Item | Evidence | Where |
| --- | --- | --- |
| the copied-buffer guard is on the unit | live `/private/var/ngpu/addons/NativeAdrenoMetal.bundle/Contents/MacOS/NativeAdrenoMetal` reads CDHash `1b91e2af`, sha256 `0e8cef00...`, and the swap survived a reboot | `logs/ul187metal-bundle.log` 21:56:20, board read at 22:14 |
| the churn no longer kills the window server | two fullscreen legs on one boot (21:57:47), both `done: PASS`; newest `WindowServer-*.ips` is 20:43:03, before that boot | `logs/ul187b-fs1-fsleg.log`, `logs/ul187b-fs2-fsleg.log`, `/Library/Logs/DiagnosticReports` |
| the fixed contract is published | `IOMFBDisplayRefresh` min = max = `0x2222222` (1/120 s in 32.32), step 0, `displayMinRefreshIntervalMachTime` 199999 (1/120 s at 24 MHz) | `ioreg -l` on the ul188 boot (22:17:01) |
| the family answers the contract | `NativeGopDisplay: get_timing_attributes_gated(fixed 0): 120 Hz, min = max 0x2222222` | `logs/usb-console/ul188-first-com.log` 3259, 3269 |
| the client target moved | `display-link target cadence: 119.05 Hz over 7141 intervals, p50/p99 8.33/8.84 ms, 72 off the vsync grid, 59 missed vsyncs, 0 duplicates`; the same probe on ul185 read 57.64 Hz over 3458 intervals with 3750 missed vsyncs | `logs/ul188-daily.log` 22:26:26 against `docs/results-2026-12-08-the-panel-latches-at-120-hz-while-clients-present-at-57-hz-because-the-refresh-contract-is-not-armed.md` |

The owner's complaint that started this - the pointer drags behind the trackpad - is the same measurement: with the family answering 1/60 s, every client paced itself at 60 Hz on a panel the DPU already scans at 119.93 Hz. The clock half is closed.

## 2. The half that is not closed: what reaches the panel, and what it costs

`glass shown 3557 presentations in 74.7 s = 47.64 Hz at the glass` (`logs/ul188-daily.log` 22:26:25) with `cadence context: WindowServer CPU 73.5 % before the probe, 77.4 % after`. The target is now 119 Hz and the presentations reaching the panel are fewer than the 57.01 Hz measured on ul185, while WindowServer spends three quarters of a core. The busiest process at idle is `WallpaperAerialsExtension` at 27.6 % on top of WindowServer's own 74.6 %, which is the CPU-painted compositing path of `docs/results-2026-12-06-the-cpu-paints-every-group-on-this-board-into-malloc-and-into-a-surface.md` paying for four times the frames. Arming the contract moved the ceiling from the family's slot to the compositor; the next ceiling is that, not a missing boot argument.

## 3. The new failure this round found: the GPU process dies in the command-stream allocator

Two reports during the two legs, one per leg: `/Users/piano/Library/Logs/DiagnosticReports/com.apple.WebKit.GPU-2026-12-08-220801.ips` and `-221035.ips`. The newer one: `EXC_BAD_ACCESS / KERN_INVALID_ADDRESS at 0x80ad0a55f8` on thread queue `CA::CG::Queue`, `vmRegionInfo` "not in any region", and the stack

```
libvulkan_freedreno.dylib  tu_cs_alloc(tu_cs*, unsigned int, unsigned int, tu_cs_memory*)
libvulkan_freedreno.dylib  tu_push_descriptor_set<(chip)8>
libvulkan_freedreno.dylib  vk_common_CmdPushDescriptorSetKHR
NativeAdrenoMetal          metal2vulkan_runtime::recorder::thunks::cmd_push_descriptor_set
NativeAdrenoMetal          metal2vulkan_runtime::binding::push_set
NativeAdrenoMetal          metal2vulkan_runtime::render::Recording::record -> RenderLowering::draw_resident -> draw -> draw_indexed
NativeAdrenoMetal          nmb_render_draw_indexed -> -[NBRenderEncoder drawIndexedPrimitives:...]
```

The window server is not in this stack: the guard fixed the death that used to take the desktop, and what remains is the sandboxed GPU helper being handed a `tu_cs` the allocator cannot read, which is a command-buffer lifetime problem inside the Turnip dylib reached through the bridge's push-descriptor thunk. It is the shape of the owner's report that the page flickers and the audio stops after a few fullscreen toggles. This is the first pair of reports of that name on this unit, so the A/B that decides whether the new bridge brought it is to boot `NativeAdrenoMetal.prev` (the bytes the unit ran all of 2026-12-08 before 21:56) and run the same two legs.

## 4. Instruments corrected on the way, because each one was grading a boot that did not exist

- `tooling/native/metal-bundle-swap.ps1` wrote to `/Library/GPUBundles`, which on this line is the seed's hidden copy: what the GPU driver loads is `/private/var/ngpu/addons/NativeAdrenoMetal.bundle`, bind-mounted read-only at `/System/Library/Extensions`. The path is now `-Bundle` with the addons path as the default, and the wait loop re-resolves the link-local address, which changes on every boot (`458c3e0e`).
- `tooling/native/session-gate.ps1` matched the console user against anchored patterns, and `fullscreen-leg`'s own board helper joins the ssh answer with a space (`Str`), so a healthy desktop - `piano` on the console, Finder 1259 - read as "unreadable" and both legs stopped at exit 6. It matches tokens now (`dcdc154f`).
- The seed staging in `tooling/k27/stage-soft-metal.py` cannot copy into the seed on this Mac: macOS 27 mounts the seed's APFS volume read-only, and the copy exits 1 before the ESP is built. The bundle never went into the seed on this path anyway (the header of `tooling/k273/recipes/metal-bundle-update.sh` says the bundle reaches the tablet through the swap), so the ESP was built with the trust cache the tool writes before that copy: the base was the cache the panel actually runs (`out/turnip-a830/stage/kernel.macho.trustcache`, `688a1a9b...`), plus the new plugin, a strict superset, so `NativeAdrenoMetal.prev` is still admitted.
- The `codesign --verify --strict` gate in that staging script fails on this bundle layout for the shipped bytes as well as the new ones (no `_CodeSignature`, `Sealed Resources=none` on both), so it now verifies the standalone binary.

## 5. What is not believed yet

- The driver's own credential `refresh contract: 120 Hz ...` was not printed in `logs/usb-console/ul188-first-com.log`, although the attributes it publishes are the 120 Hz ones and the gated reader answers 120 Hz. The publication happened; the sentence did not, and until that is explained the credential used is the published dictionary.
- The touch axis rows still read FAIL in the daily table: the newest measured-good verdict is from boot `1796300397` and this boot is `1796739421`, and the tool refuses an axis verdict from another boot (`logs/ul188-daily.log`). It needs a finger, on this boot.
- The three cold boots, the two Android->macOS->Android rounds, and the write-then-reboot check are still ungraded on this line.