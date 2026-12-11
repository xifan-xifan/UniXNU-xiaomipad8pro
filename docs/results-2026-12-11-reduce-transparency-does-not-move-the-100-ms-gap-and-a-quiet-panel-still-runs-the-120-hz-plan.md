# Reduce transparency does not move the 100 ms gap, and an open page still moves the scanout at zero latches (2026-12-11)

Two owner-visible complaints were on the table: the fullscreen enter/exit reads as a hitch, and the white controls on a page
plus the desktop's calendar and weather plates show nothing until the pointer is on them. The owner's own guess was the glass
effect. This round tested that guess, cleared three beliefs that turned out to be wrong, and left one instrument unable to
grade the paint path.

## The glass A/B: the setting moved, the gap stayed

Same commit both arms (`0264ee90`, the installed line `ul237-flip0`), same page, six toggles every 6000 ms, one variable:
Reduce Transparency. Logs `logs/glass1211-glasson-fsleg.log` and `logs/glass1211-glassoff-fsleg.log`.

| arm | enter animation | frames | cadence min/med/max | 100 ms buckets with nothing presented |
| --- | --- | --- | --- | --- |
| transparency on (default) | 1076 ms | 129 of 129 | 106 / 120 / 127 | 1 |
| transparency off | 1394 ms | 166 of 167 | 119 / 126 / 140 | 1 |

The arms are two settings, not one setting measured twice: the animation length and frame count both changed. What did not
change is the gap - one hundred milliseconds inside a transition in which no frame reached the panel, in both arms, in the
same place. The glass effect therefore is not what makes the transition read badly, and the same conclusion applies to the
hypothesis that the invisible controls are a vibrancy artefact: turning vibrancy off does not restore them, because it was
never the variable. The paint path answer still has to come from the ink ladder, not from this arm.

## Three beliefs corrected on the bench today

1. The c17.8 Metal bridge swap was listed as the next move for the compositing faults. It is already the running plugin:
   `codesign -dvvv /private/var/ngpu/addons/NativeAdrenoMetal.bundle/Contents/MacOS/NativeAdrenoMetal` prints
   `CDHash=1b91e2afeaad7b10292fde068bb3a9e06b60a41c`, and `NativeAdrenoMetal.bundle.prev` sits beside it, which is what the
   swap script leaves behind. Nothing is pending there; the faults survived the bridge that was supposed to fix them.
2. `WidgetRenderer.framework/Versions/A` with only `Resources` and `_CodeSignature` was read as a hole in our install. The
   control machine (mac-lan, macOS 27.2.1) has no on-disk `WidgetRenderer` either - `ls` and `file` both report no such
   file - and `ChronoCore.framework/Versions/A` shows the same shape. Those binaries live in the dyld shared cache, so the
   missing file is Apple's layout and not ours. The calendar and weather plates still have no content host; the reason is
   elsewhere.
3. `mac-lan:~/Codex/tip-main` carried an "uncommitted" diff in `DpuFlip.{h,cpp}`, `tests/dpu_flip_host.cpp` and
   `NativeGopDisplay.cpp` that looked like flashed-but-uncommitted code. The four working-tree blobs hash equal to
   `fork/main`'s blobs (`1014c492`, `738d0338`, `44860c79`, `e90731ec`): the checkout was simply four commits behind, at
   `995b3a02`, and `d176a068` had already committed that work. The tree is now at `fork/main` (`0264ee90`) and clean, so
   what is flashed, what is built and what is pushed are one lineage. The kext rebuild on that tree is green:
   `ul236-kext.sh` gates passed with `DpuFlip.o cc3cec6aea8f766c`, `NativeGopDisplay.o 9d5e7c3d3bdc7a23`, twelve host-test
   lines reading `host tests passed` or `checks, 0 failures`, and no red line in `logs/kext-1211-build.log`.

## What an idle tablet is actually doing

`top -l 2` (second sample, so instantaneous), nothing running by hand:

```
0      kernel_task      94.3 155/8
1278   duetexpertd      71.6 12/1
158    WindowServer     53.9 21
1170   MenuBarAgent     19.0 13
```

`duetexpertd` had been up 82 min and had burned roughly 53 min of CPU; `kill -9` brought it straight back under
`com.apple.coreduetd`. One core is busy on a tablet that looks idle. Do not read this through `ps`: `ps` printed
`WindowServer 95.6 %CPU`, which is a lifetime average over a two-day boot and not a runaway.

The panel itself is genuinely still at idle: `machdep.piano_dpu_snapshot`'s `latched` counter advanced 0/s across two
separate 2 s windows after Finder was restarted. It still runs the 120 Hz plan, because the down-shift never arms:

```
machdep.piano_dpu_idle_state: state=refused bits=0 hz=120 target=120 idle_hz=60 dark_hz=30 idle_ms=1100 deep_ms=0
display=on armed=0 initial_window_retries=0 content_frames=0 dark_idle=0 transitions=0
machdep.piano_dpu_direct_scanout: hits=21207 fallbacks=45592 disabled=0 ...
```

`state=refused` with `armed=0` and `content_frames=0` says the idle refresh path was never offered a quiet window it would
take, and 45592 fallbacks against 21207 direct hits says most frames still come through the composited route.

## The instrument faults found while measuring, and what they cost

- The fullscreen leg decided "the harness never started" by grepping its own log file, which the harness only flushes when
  its buffer fills. It has been checking a file that was always behind, and every round started grading against a ledger it
  had just disowned. The leg now asks `pgrep -x piano-fs-loop` first and the file second; the arm then confirmed the harness
  at 4 s instead of claiming failure at 16 s.
- The driver-side audio feed probe says `FAIL (fed 0 periods)` on every arm, including arms where the sound ledger shows a
  start and a stop in order. It only watches the mix graph, and this build plays through a passthrough stream, so the line
  now says so in the log instead of being re-derived every round.
- The glass A/B restored the preference each arm read - but the second arm reads the value the first arm wrote, so the pair
  ended by putting the experiment's own override back. That is how the tablet ended up with Reduce Transparency on:
  `defaults read com.apple.universalaccess reduceTransparency` as the console user answered `1` after the run. It has been
  cleared (`defaults delete`, and the read now reports no such key), and `GlassAB` ends with `GlassPrefClear` so an A/B
  cannot leave the owner's desktop changed.

## Still blocked: the paint path cannot be graded on this boot

`tooling/native/ink-ladder-check.ps1` failed to get a panel shot three times (12:28, 12:35, 12:38) with
`gop-shot: scanout kept changing; retry on a still frame`, each time while the ladder page was open - even though the DPU
reported 0 latches per second at the same moment. So the retest of the primitive family that vanished on 2026-12-06,
including the `mask-image` cells that painted nothing and are the best explanation for page controls that appear only under
the pointer, still has no number on this stack. The next step is to find what `gop-shot` compares and why it moves with
nothing latching; until then `mask-image` remains measured on `ul224-keeprace` and not on the installed line.

## Addendum, same afternoon: the moving scanout was our own leftover, and a quiet panel captures as black

The three failed ink-ladder rounds were not the panel's fault. Each leg submitted its harness with
`launchctl asuser 501 launchctl submit`, and the cleanup called `launchctl remove` in root's system domain, so the job in the
console user's domain was never removed: six of them were still registered (`piano.fsl.fs1211b`, `piano.fsl.fs1211c`,
`piano.fsl.glass1211-glass{on,off}`, `piano.fsl.glass1211e-glass{on,off}`), each relaunching its player as soon as it
exited, five `piano-fs-loop` processes at a time with `ppid 1` and 5-23 s old. `launchctl procinfo` showed the surviving
process still writing to `glass1211-glassoff`'s log, which is how an hour-old round was still moving the panel. They are
removed, the leg's cleanup now names the console user's domain in all three places, and the leg ends with an unconditional
`teardown:` line; after the next round it reported `left= 0-jobs=1`, and that one job was the previous round's label - once
it too was removed, `harness=0 jobs=0` and it stayed there.

With those gone the shot succeeds, and it is **all black with a cursor**: `gop-shot` prints `source=boot format=BGRA`,
which the repo already documents as the DPU's software target falling back to the boot framebuffer (`DpuFlip.cpp`,
`scanoutRead` with `boot` true). A live capture needs `source=flip`. So the ladder now fails for a different reason than
before, and the two conditions fight each other: gop-shot refuses to shoot while the scanout moves, and a scanout quiet
enough to shoot is a scanout no longer served by a readable flip target. `machdep.piano_dpu_idle_state` says the same thing
from the other side: `state=refused ... armed=0 content_frames=0`, so nothing hands the idle panel a readable target.
`mask-image` therefore still has no number on the installed line, but the reason is now precise and instrumented: capture
during a live flip target, or teach the capture path to read the panel while the target is the boot frame.

## Evening of the same day: three cold-boot rounds, and one of them parked

The cross-boot marker moved to `~/Piano-marks` has to earn its keep across real power-offs, so `cold-boot-round.ps1` ran with
`-Mode shutdown`, which asks the board to shut down and then waits for the unattended power-on.

Round `m1211c1` was clean end to end with nobody near the tablet: shutdown accepted at 13:06:22, the board powered itself back
on and its new `kern.boottime` is 13:06:48, the marker `m1211c1.txt` read back with the same MD5
(`d3e3dde93b426b096ae94a7458ccc065`) from the new path, the Data store came up `state 2 (resumed)` on the same seed
`b2583ea5`, the 180 s health line read `healthy; restart reason normal` with the watchdog on and 23 pings (longest gap 10.0 s),
and the harness leak stayed shut: `harness=0 jobs=0` on the far side of the reboot. The link-local address moved
(169.254.204.159 to 169.254.2.26), which the round follows and an ad-hoc ssh does not.

Round `m1211c2` found a real fault in the restart path: after a 7232 ms userspace teardown, launchd's forced `reboot(2)`
returned with **opts 0** - a sync that reports success without restarting - and the console confirmed PARK, so the board sat
alive with no userspace. Its own `piano-restart-failover` ended that without a hand: by 13:17 the tablet answered ssh again
on a new address (169.254.193.22). The round still graded the round as PARK because its wait watches console lines only, and
this boot's console lines never reached the transcript. One PARK in two rounds is the number worth carrying; the wait and the
verdict now both read the board's own boot epoch against the epoch recorded before the request (`8c523350`, `13465686`), so a
board that restarts itself is credited instead of condemned, and a board that really sits parked still exits 3.

One correction against the midday note: `duetexpertd` at 71.6% was not standing idle load. On the round's fresh boot
`top -l 2` has no `duetexpertd` in its top five and `kernel_task` sits at 36% while the boot settles, and
`/private/var/db/piano-userland/idle-quiet-policy` is on the receipt list with `duetexpertd` among the suppressed buckets
(`docs/userland.md` section 6d). The number was sampled while the fullscreen legs were churning windows, so it measures the
instruments, not the tablet.
