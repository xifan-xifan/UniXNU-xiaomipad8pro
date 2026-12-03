# 2026-12-04 00:20 the flicker is state-dependent, and no pointer input we can post reaches WindowServer

Follows `docs/results-2026-12-03-dragging-the-pointer-flickers-and-every-swap-of-this-boot-was-a-direct-flip.md`.
Two things settled tonight, both by taking the panel's own picture rather than by reasoning about the drivers.

## The flicker came and went by itself, so it is a state and not a build

The owner reported the drag flicker at 23:32 on the installed set (frontend 0021, boot 23:13:30) and said at
00:0x on the same set, after three reboots, 现在就不闪了. Nothing was reflashed in between; the ladder of 23:35
(`logs/flicker-ladder-2.log`, all three knobs read back at their installed values at 23:37:29) had already
restored everything. So the defect is a state the machine falls into and out of, like the good/bad frame-rate
state of `docs/results-2026-12-03-three-leaked-holds-cost-every-frame-the-whole-fence-budget.md`, and the ladder's
per-stage verdict is worth taking only while it is actually reproducing. What the counters of the flickering boot
did rule out is recorded in the previous file: 38,953 direct plane-0 flips against one copy, damage copies inert,
no `flip refused`, 0 dropped, 0 stalled ticks.

## We cannot synthesize the drag ourselves

`piano-pointer` grew a `drag` mode (`cbd09848`), and `gop-shot` was rebuilt on `mac-lan:~/Codex/upstream-tip`
(35,288 B) and staged at `/Users/Shared/gop-shot`. With both on the tablet, a 20-step drag from (400,700) to
(1100,700) - run as root and again through `launchctl asuser 501` - changed nothing on the panel:

    /Users/Shared/gop-shot before.png; launchctl asuser 501 /Users/Shared/piano-pointer drag 400 700 1100 700 20 20
    /Users/Shared/gop-shot after.png
    panel-shot-diff.ps1 -A before.png -B after.png   ->  diff=0

`machdep.native_gop_flip_lossless` stayed at 1, so both stills are the same flipped surface: CGEvents posted from
an ssh session never reach WindowServer, whatever the bootstrap context. That also explains the parked
`cursor 10.0 10.0` that `piano-pointer` reports - the panel is 1600x1068 points at `display-scale` 2, and the
still at `logs/panelcheck-textboot.png` shows the arrow parked at the top-left, so the reading is honest and the
pointer really has not moved since that boot. My first run of `tooling/native/panel-drag-shots.ps1` asked for
900..2400 pixels, which is off-screen in points, and produced 22 byte-identical stills; the defaults are now in
points and `-NoDrag` leaves the motion to a finger (or to `piano-touch-inject`), which is the only pointer source
this unit has.

Two things this unlocks for the next attempt at the flicker: the shot loop and the pixel diff
(`tooling/native/panel-shot-diff.ps1`, bounding-box aware) run without anyone watching, and a whole-panel
difference between two stills of a *still* desktop is a transient frame, no opinion required. What it still needs
is pointer motion, which means the owner's hand on the glass or a boot line with `piano-touch-inject=1`.

## The two cold legs so far, and why the chain was stopped

`overnight-suite.ps1 -Prefix ul95fixacc` at 23:41:52: cold1 (shutdown) wrote `76cd00a55c9ef43620cabcfd1b4375bf`,
rebooted and read it back. cold2 (console `reset`) wrote `2ecf96309e37bcab...`, reset at 23:46:52, and the marker
was read back by hand at 23:57 (`Desktop` at 91 markers) - but ssh took over eight minutes to become reachable and
the round was still waiting when I stopped the chain at 23:51 to take the touch verdict while the owner was at the
glass. The owner was away, `logs/ul95-axis-live.txt` stayed at `cursor 10.0 10.0` for 20 minutes and the console
showed the raw plane at rest (`delta -11..+17`), so the axis verdict is still the `logs/touch-axis-ul92-*.json`
pair carried since ul92.

`PianoWifiEthernet` was moving frames in and out on that boot (`en0 ... flags 0x8863`), the boot guard said
`healthy ... exec of launchd at 1 s`, and WindowServer and loginwindow were running, so the slow ssh is a join or
lease wait, not a dead boot. Related: `piano-usb-net=1` is in the boot line and the Windows side enumerated the
gadget (UniXNU piano network, 480 Mbps, self-assigned 169.254.142.124), yet `169.254.80.2` never answered. If the
debug address came up reliably, no leg of the chain would ever wait on Wi-Fi again - worth checking on the tablet
with `ifconfig -a` on the next boot.

The owner's photo of a screenful of boot text was the pre-GUI moment of a console-reset boot, not the current
state: the 00:03 still of the scanout shows the desktop, the Dock, the marker files and Safari on the probe page.
'
