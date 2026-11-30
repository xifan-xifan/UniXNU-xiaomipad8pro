# 2026-11-30 midday: the bench is unplugged, and two claims in the morning audit do not hold

Read-only. Nothing was touched on the tablet.

## The bench, measured at 12:2x

- The console has had no port to open since the resident capture started. `logs/usb-console/resident/com-1130-1206.log` writes
  one line a minute, `alive: 0 port(s) open, 0 byte(s) since the last beat`, through 12:22. On Windows,
  `[System.IO.Ports.SerialPort]::GetPortNames()` is empty and `Get-PnpDevice -Class USB` shows only hubs, one storage device and
  one composite device - no Qualcomm/Android boot interface and no USB-serial adapter.
- The tablet is not on the Mac either, and not on the network. `mac-lan` reports no `USB Product Name` in `ioreg -l` at all, and
  `/dev/cu.*` is only the three built-in ports (Bluetooth, debug-console, wlan-debug). All eight hosts in the ARP table of
  192.168.31.0/24 were probed on 2222, 5555 and 5037: nothing open.
- So the current blocker is the bench, not the installed software: the tablet is off or unplugged, and the UART adapter is
  attached to neither host. No host-side retry, seed or reboot changes that.

## The sentence about a guard power-off is not in any log

`results-2026-11-30-night-layout-audit.md` carries "guard: watchdog timeout with no console output; powering off, hold the power
key for ten seconds to restart" as console output from 23:35, and builds a blocker out of it. It is not console output. The phrase
is absent from every file under `logs/` (`rg -a -F --no-ignore "hold the power key" logs`), from the tracked and untracked sources
in this repository, from `patches/`, and from `mac-lan:~/Codex/k27-tree`, `~/Codex/k27work` and `~/Codex/UniXNU-xiaomipad8pro`.
The only files there containing "powering off" are the prebuilt Apple kernels under `kdk-pkg` (`kernel.release.t6030` and
friends), which print nothing on this board.

The night also contradicts the story: the switch legs kept producing evidence after that minute -
`logs/switch-rounds/1129-234328-to-android-ul30b-sw1-android.md` (23:43), `1129-234920-to-android-ul30b-sw2-android.md` (23:49),
`1129-235936-to-macos-ul30-cal-macos.md` (00:04) - and the console captures from those runs contain only ordinary PianoTouch and
PianoAudio lines, with no `not healthy`, no `power off` and no watchdog bite. Treat the sentence as unquoted and the 23:35
silent-power-off event as unevidenced.

## The kernel source we said we did not have

The same audit says the silence path would need kernel source that is "in no tree we hold". `mac-lan:~/Codex/k27-tree/out/k27/xnu`
is the patched k27 tree - it carries `osfmk/arm64/piano_guard_policy.h`, and the guard's own sysctl and `kern_exec.c` hooks - and
its build product `out/k27/kernel-k27-0066-native.macho` (27,557,496 bytes, 11-26 05:52) is there. Changing the boot guard is
possible on that machine; the tree sits behind the current series (patches/k27 now reaches 0077), which is the work before any edit.

## What this changes for unattended runs

- The thing to fix first is not a kernel branch, it is the bench: put the UART adapter back on the host that flashes, and get the
  tablet powered on. Both need a hand.
- Then re-run the second switch round with the sync rule already in `switch-round.ps1`, because the loss at 09:52 still has only
  one evidence-backed suspect: `docs/halt.md:112` says the serial `reset fastboot` path does not sync, so a macOS-to-Android
  switch was a mid-write hard reset of the Android `/data` as far as Android was concerned.