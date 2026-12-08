# 2026-12-08 - Two WindowServer deaths inside the bridge's copied-buffer scan: the real reason tonight's page legs measured nothing

Two WindowServer crashes, five minutes apart, on the same installed boot of `ul185-nogl`
(`c74b0c8b62b469d0…`, `piano-gpu-gl=0`), and one named culprit stack. Each death takes the Aqua session with it,
loginwindow falls back to the login panel, and every leg that opens a page then measures the absence of a desktop
instead of the thing it claims to grade.

## The deaths

| Time | Report | Faulting thread | Stack |
| --- | --- | --- | --- |
| 19:56:14 | `/Library/Logs/DiagnosticReports/WindowServer-2026-12-08-195614.ips` | 16, `native-metal-encode` | `_platform_memmove` <- `metal2vulkan_runtime::copied::CopiedBuffers::copy_in+264` <- `command_buffer::CommandBuffer::commit_now+17468` <- `commit_settled` <- `commit` <- `nmb_command_buffer_commit` <- `-[NBCommandBuffer submit]`, all in `NativeAdrenoMetal` |
| 20:43:03 | `WindowServer-2026-12-08-204303.ips` | 14, `native-metal-encode` | identical, frame-for-frame |

Both are `EXC_BAD_ACCESS (SIGSEGV) KERN_INVALID_ADDRESS`, both a page-aligned address (`0x126eae000`,
`0x1257af000`), both with `termination` unset and no `asi`: a read that walked off the end of what used to be mapped.
The 20:43 one arrived during `fullscreen-leg` between toggle 4 and toggle 5, which is also the shape of the owner's
"fullscreen in and out a few times and then nothing" report; the harness's own tail names the same event
(`HIToolbox: received notification of WindowServer event port death`, then `No session list!`).

## What the shipped runtime does with those pages

`metal2vulkan-runtime/src/copied.rs` keeps a host-visible `VkBuffer` beside a caller's buffer whose pages the bridge
could not import, and at **every commit** compares and copies the caller's bytes in place
(`CopiedBuffers::copy_in` -> `sync`, which reads `entry.pages` directly). The comment over `unsafe impl Send for Entry`
promises those pages "stay mapped while the buffer's import lives". WindowServer's `MTLBuffer` release path does not
keep that promise while a copy is still registered: the deallocator runs, the pages go, and the next commit's scan
reads them. That is the whole crash: our scan is racing the caller's `free`, on a WindowServer thread, in a kext-adjacent
plugin, so the process that dies is the window server.

## The fix is upstream and it is not in what we ship

`tooling/metal/c179/bridge-inputs/recover-c178.patch` carries the upstream answer twice over:

- `CopiedBuffers::retire_overlapping((pages, length))`, called from `Release::run`, deregisters every copy overlapping a
  range whose caller is about to unmap it, so the scan never sees a dead range;
- `sync` reads and writes the caller's side **through the kernel** (`mach_vm_read_overwrite`), so a page that went early
  answers unreadable instead of faulting, and only the copy's own mapped side is touched directly.

The pair comes with the host test `copied_copy_in_over_pages_the_caller_unmapped_does_not_fault`
(`crates/metal2vulkan-runtime/src/tests/copied.rs`), whose comment calls it "the WindowServer crash's fix".

The audit of what is on the unit says the fix is absent: `/System/Library/Extensions/NativeAdrenoMetal.bundle/Contents/MacOS/NativeAdrenoMetal`
is 23,338,752 bytes, `sha256 630786a49a45527406c9e6fd…`, `grep -a -c copied-host-pages` finds the fallback (1) and
`grep -a -c retire_overlapping` finds its guard **0** times. The bridge we run is the copied-buffer fallback without
the copied-buffer lifetime rule.

## What the lane is

`tooling/metal/c179` documents it end to end: `prepare-bridge.sh c178 <metal2vulkan-git-repo> <dir>` reconstructs the
inputs (translator `624bab3918de5b978e1101517abca2b4fa426565` plus `recover-c178.patch`, checked against the recorded
tree digest `2339edba…`), `tooling/metal/build-metal-bridge.py` builds `bridge.a` with the Rust nightly the manifest names
(`nightly-2026-11-15`, `-Zbuild-std`, the `arm64e-apple-darwin.json` target spec), and `relink-plugin.sh` relinks
`NativeAdrenoMetal` over that archive with our frontend patches, gated on the frontend digest `8a4ba451…`. The Mac has
Xcode 27.2 (27B52) and SDK 27.2, which is what the recipe asks for. The plugin then goes on the unit through
`tooling/k273/recipes/metal-bundle-update.sh` (the ESP carries a trust cache holding both CDHashes) and
`tooling/native/metal-bundle-swap.ps1`, whose `.prev` is the way back.

Grading is the death itself, not a proxy: the fullscreen leg's 8 toggles twice over with no `WindowServer-*.ips` after
the boot, plus `grep -a -c retire_overlapping` on the live binary.

## Auto-login is not the problem, and one stored secret is

The 20:30:43 boot proves the unattended path: `autoLoginUser=piano`, `autoLoginUserScreenLocked=false`,
`/etc/kcpassword` (12 bytes, `private/mkpw-123456.py`'s 11-byte recovered key) decrypts to the account password,
`dscl . -authonly piano <it>` accepts it, and the console reads `piano` with Finder at 1230 within the minute. The login
panel we then kept meeting was not an auto-login failure - it is where loginwindow parks after the window server dies,
and it does not retry auto-login in the same boot. `lastLoginPanic` was set (`818423772.025135`) and is now deleted;
whether it suppresses the *next* boot's auto-login is untested, because the next boot logged in on its own.

One stored secret is wrong and would type the wrong thing: `private/piano-account-password.txt` line 1 is refused by
`dscl . -authonly`, so `tooling/native/desk-login.sh` (which reads `private/login.secret`) would mistype at a login panel.
Regenerate it before using HID login again.

## Instruments fixed on the way

- `tooling/native/session-gate.ps1` (new): one unquoted ssh read (`stat -f %Su /dev/console`, Finder's pid) answers
  whether a desktop exists, and six page legs now stop with exit 6 instead of grading an absence. `Test-AquaSession`'s
  report is piped to `Out-Null` because these legs' `L` returns its line: a log line on the output stream made
  `if (-not (Test-AquaSession ...))` never fire, which is how `gatedemo` ran a blind round anyway.
- The Safari probe's first valid round (20:40, with a session): `VERDICT: PASS - 3 of 3 starts left a running Safari,
  and no Safari or WebContent report appeared`. `piano-gpu-gl=0` therefore keeps Safari out of the CGL gate without
  keeping it out of the desktop; that argument can now be run on pages instead of on crashes.
- `piano-fs-loop` runs with a session and reports its beats (`fs: entered fullscreen at 6002 1600x1068`,
  `transition enter 647 ms frames 77 of 78`) up to the moment WindowServer died: the -6661 refusal of the 19:4x rounds
  was the missing session, not the display path.
