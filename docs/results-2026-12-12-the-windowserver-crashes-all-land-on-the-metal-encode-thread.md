# 2026-12-12 every WindowServer crash on this unit lands on the Metal encode thread, and the session now heals itself

Machine: ul241-motion (`728ef7a1...` written 04:51), macOS 27.3 (26C5035r), board `7ccdd855`.
Reports read from `/Library/Logs/DiagnosticReports/WindowServer-*.ips`, 46 files, 10 parseable as JSON from 2026-11-25 on
(`out/ws-crash/`); the rest are the 2026-12-02 batch of `__pthread_kill` aborts, which is the earlier unknown-GPU assert and a
different class.

## What the crashes have in common

Every one of the ten is `EXC_BAD_ACCESS (SIGSEGV)`, `KERN_INVALID_ADDRESS`, and the faulting thread is always
`native-metal-encode` - our Metal front end's command-encode thread, never `ws_main_thread`. The top frames are always the
command-stream side of Apple's Metal-to-Vulkan runtime handing work to Turnip:

| report | top frame | path |
| --- | --- | --- |
| 11-25 14:0x (2) | `_platform_memmove` / `tu_cs_alloc` | `metal2vulkan_runtime::copied...`, `tu_draw_state` |
| 12-08 10:2x, 17:1x, 19:5x, 20:4x (4) | `_platform_memmove` | `metal2vulkan_runtime::copied...` |
| 12-09 03:1x, 12-11 08:1x (2) | `tu_cs_alloc` | `tu_emit_input_attachments`, `vk_common_CmdPushDescriptorSet` |
| 12-10 11:0x, 12-12 07:4x (2) | `tu_cs_add_entries` | `tu_CmdExecuteCommands` from `RenderLowering::end_pass` |

The faulting address is never in a mapped region, and `vmregioninfo` answers `UNUSED SPACE AT START` / `AT END` rather than
naming a neighbour: `0x7d20708ed8`, `0x7f26c2a358`, `0x8030b250f8`, `0x81c966d818`, `0x84f7424f18`. That shape is a bad
object pointer, not a mapping that stops one page short - if the ring were merely short, the report would name the region
before the fault. Two different `metal2vulkan_runtime` builds appear in the set (`Csfv26iEYkgnf` before 12-08,
`CsfuZiW2eEyVV` from 12-10 on), and `libvulkan_freedreno.dylib` is the same uuid (`76578a4d`) throughout, so the class
survived the Metal rebase.

The 12-12 07:42 crash also names what WindowServer was doing while the encode thread died: `ws_main_thread` sat in
`encodeDrain` under `-[NBCommandBuffer waitUntilScheduled]`, `MetalContext::Flush`, `CompositorMetal::composite`,
`desktop_window_effects_update`, `run_timer_pass` - the desktop-effects timer compositing the glass, which is the same path
the owner's white-on-translucent controls live in. Both dylibs are ours to ship but not ours to build:
`NativeAdrenoMetal.bundle/Contents/MacOS/{NativeAdrenoMetal,libvulkan_freedreno.dylib}`, inputs pinned by tree hash in
`tooling/metal/build-turnip-a830.sh` (`MESA_PIN 72651a5e`, `FRONTEND_PIN 8a4ba451`), and neither Mesa nor the front end is on
this host, so nothing here is patchable from this repository today.

Frequency: one crash per day across 12-08 to 12-12, always after tens of minutes of real use, and the owner's reports that
match are the fullscreen flicker-and-freeze, the mouse-drag flicker and the touch dead-stop. We cannot fix the crash from
this tree this week; what we can refuse is the consequence.

## The consequence was a park, and a loginwindow restart does not clear it

After the 07:42 crash the panel lit up again on a new WindowServer (pid 158 to 8800) but `stat -f %Su /dev/console` read
`root`, no Dock, no Finder, and the screen was the login panel with `autoLoginUser = piano` set. Measured on the same boot at
08:17: `kill -9` of WindowServer reproduced it exactly, and `launchctl kickstart -k system/com.apple.loginwindow` does
restart the job (pid 4834 to 5539, log line `setAtLoginwindow to 1`) - but the loginwindow log contains no auto-login attempt
at all and the console stayed `root` for the ten minutes we watched it. Auto-login runs at boot and only at boot.

## The heal: reboot, budgeted

`tooling/userland/piano-session-heal/piano-session-heal.sh` checks the session-gate read every 10 s - console owner equals
`autoLoginUser` and Finder is running - and after 60 s of misses past a 240 s boot grace it logs to
`/var/log/piano-session-heal.log` and runs `shutdown -r now`. `piano-session-heal status` prints the read for the host.
Budget: 3 reboots per boot, 300 s apart, counted in `/var/run/piano-session-heal.state`, and after the budget it says
`budget spent` and leaves the unit for a host instead of looping the machine. Installed as
`/usr/local/libexec/piano-session-heal` (root:wheel 755) with `/Library/LaunchDaemons/com.unixnu.piano-session-heal.plist`
(root:wheel 644, `KeepAlive`), recorded in `configs/userland.toml` so the stager carries it into the next seed.

End-to-end on this unit, no hand on it:

    08:17:22  kill -9 WindowServer (pid 4493 replaced, session gone)
    08:17:32  console=root finder=-                     (first miss)
    08:23:36  heal: console=root want=piano miss=6 up=586s heals=0 - rebooting
    08:24:24  no link-local address (down)
    08:25:07  up 1 min, console=piano, Finder 1176      (desktop back)

Two things worth keeping: the two obvious parses that were wrong here were `sysctl -n kern.boottime | sed s/.*sec = .../`,
which matches the `usec` field because the leading `.*` is greedy (the script uses `awk {print $4 + 0}`), and
`plutil -p .../com.apple.loginwindow.plist | sed s/\"autoLoginUser\" = \"...\"//`, which came back empty - `defaults read
/Library/Preferences/com.apple.loginwindow autoLoginUser` answers `piano` directly.

Still open, in order: the crash itself needs Mesa plus the Metal front end as source, so it is an upstream item; a lighter
heal (type the password through `tooling/native/win-hid-input.py` instead of rebooting) needs a password we control, and
changing the account password without the old one would leave the login keychain locked, so it is not a free win. The
`/etc/kcpassword` on this unit is 12 bytes, i.e. an 11-character password, which is why the owner's `123456` no longer works
at that panel.