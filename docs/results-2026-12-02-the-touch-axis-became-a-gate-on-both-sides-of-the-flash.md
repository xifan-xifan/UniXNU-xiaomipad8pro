# 2026-12-02 - the touch axis became a gate on both sides of the flash

## Why this needed a gate at all

The owner has said some version of "the up/down is reversed" five times across six install sets. The knob behind it is
`piano-touch-flip`, and it has moved 0 -> 2 -> 0 -> 2 in that span (`artifacts/ARTIFACTS.md`, the ul31, ul35, ul41 and
ul45 sections), each move hand-edit on the build command line, each one landing on the board before a finger graded it.
Nothing in the loop compared a new image with the last verdict the glass had actually given, and nothing kept an old
verdict from satisfying the checklist row under a new configuration:

- `logs/touch-axis-latest.json` was one file, overwritten by whichever probe ran last, so a left/right pass could stand in
  for a missing up/down measurement (the owner had to volunteer 左右没问题 out loud for that row to mean anything).
- The record did not store what the board was configured with, so a `normal` verdict taken under `piano-touch-flip=0`
  kept passing boots running `piano-touch-flip=2` - the row read "measured 25 h ago" and called it good.
- `piano-touch-flip` is deliberately not in `configs/daily-boot-args.json`: the right value is a property of this unit's
  panel and its calibration, not an approved constant, so pinning a number there would have frozen whichever value
  happened to be installed. The value is pinned to the measurement instead.

## What the loop does now

`tooling/native/touch-axis-probe.ps1 -Judge -Axis ud|lr` (the only leg that needs a finger) records the configuration it
measured under, next to the verdict: `flip` and `dpu_flip` read off the running board's own boot line, and the
`piano-touch-stage` the driver reached. That last field separates "the finger went the wrong way" from "the glass was
never read", which used to need a serial console. It now also writes one live file per axis,
`logs/touch-axis-ud-live.json` and `logs/touch-axis-lr-live.json`, which is what the two readers below consume. The
per-tag and `-latest` files are still written for the older references.

`tooling/native/daily-checks.ps1` grades each axis on its own against the knobs this boot runs (section 4c). A verdict
fails unless it is `normal`, was recorded with the boot arguments it was taken under, and names the same
`piano-touch-flip` (and `piano-dpu-flip`, when it recorded one) that the running board reports. An axis nobody measured is
a FAIL naming the exact command and the two edges to tap.

`tooling/native/acceptance-summary.ps1` needs both axes to pass, and only passes the row `touch axes match the picture
(ud and lr, on the configured flip)` when both live verdicts agree with the configured flip. While fixing the row the
stage row was repaired as well: its `touch: FAIL` alternation was matching the axis rows' FAIL lines, so a boot whose
driver reached stage 7 was recorded as a driver that never reached the glass.

`tooling/native/esp-write-round.ps1` is the gate in front of the hardware. It reads `piano-touch-flip` out of the image's
build record and refuses the write (`FAIL-0c`, exit 9) when the image moves it away from the newest measured-good verdict
in `logs/touch-axis-*.json`, with the message naming both values and the file that measured it. `-AllowTouchFlip` is the
way to run a round whose whole point is moving the knob.

## Verified

Host side, against the real logs and seeded records (`powershell -NoProfile -File tooling/native/acceptance-summary.ps1
-Prefix ul64`), and against extracted copies of the two new blocks run over fixtures in a scratch directory:

- no verdicts at all: both axes FAIL "never measured", summary row `missing`;
- `ud` normal under the live flip, `lr` normal under a different one: `ud` PASS, `lr` FAIL naming both values, summary FAIL;
- a pre-change record whose `flip` field is absent: FAIL "measured before the probe saved the boot arguments";
- both axes normal under the configured flip: both PASS, summary row PASS with the configured line quoted;
- pre-flash gate, image runs `piano-touch-flip=2`: accepted against a verdict recorded under 2, refused with exit 9
  against one recorded under 0.
- the stage row now reads PASS for `ul64d` (`touch stage: 7`, `piano-touch-frames = 9306`), where the same logs used to
  produce FAIL.

To be run on the board: one `touch-axis-probe.ps1 -Judge -Axis ud` and one `-Axis lr` on the installed set, then a
`daily-checks` pass to see the two new lines. Until someone taps both edges, the axis row of the acceptance record reads
`missing` and the pre-flash gate has nothing to compare against, so the gate that protects the next image is the summary
row plus the owner refusing a set whose axis they can see is wrong.

## Still open on this leg

`ul64d` at 01:37 shows the driver at stage 7 with 9,306 frames decoded while the owner's report was that touch answered at
first and then stopped answering at all. A stage-7 driver with a live frame counter and a dead pointer is a different
fault from a reversed axis, and the axis gate will not catch it: the next thing to read on that boot is whether
`piano-touch-frames` is still advancing while the pointer is frozen, which is a one-shot `ioreg` diff over ssh.
## Two holes closed the same night, after the first cut

`piano-touch-inject=1` is the driver's TEST-ONLY path (TouchInject.h: root writes a scripted frame to
`machdep.piano_touch_inject` and the frame thread plays it through the same HID posting path a finger uses). A probe run
against a board built that way would have produced a `normal` axis verdict without a finger anywhere near the glass, so the
probe records `inject` with the rest of the configuration, `daily-checks` voids a verdict for a boot that runs injection
and for a verdict that was recorded while it ran, and the acceptance record fails the row naming the value. Injection is
not armed on the installed set (no `piano_touch` sysctl exists there), so this is a guard for the diagnostic builds to
come rather than a finding about today's board.

The cadence row's CPU context was not a context: `Board "ps -Ao pcpu,comm | awk '/WindowServer$/{print $1; exit}'"` is a
double-quoted PowerShell string, so `$1` was eaten on the Windows side and awk received `{print ; exit}`, which prints the
whole line. The classifier then tested `^[0-9.]+$` against `/System/Library/PrivateFrameworks/SkyLight.framework/Resources/WindowServer`
and never matched, so every run since the floor moved to 110 Hz reported `cadence: FAIL` instead of naming the saturating
swap path (`logs/ul65d-daily.log` 02:00:40 read 54.87 Hz with the CPU line unparsed). The same command written as a single-quoted
PowerShell string returns the number: 4.2 on the same board minutes later. The classifier itself is unchanged - a low
cadence with WindowServer at or over 50 % is the open swap-path item, and below that threshold it is a FAIL.
