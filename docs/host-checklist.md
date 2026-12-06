# Host-side checklist

Use this checklist on the build Mac to check the checkout and existing macOS 27.3 artifacts. Run from the repository
root in a native arm64 shell. The checks use local files or synthetic fixtures. For preparing inputs and building images,
see the [build reference](building.md). The [CI reference](ci.md) describes the hosted checks.

## Ground rules

- Leave the tablet, its live console, and the installed system alone. Use the offline verifiers and fixture tests below.
  Keep line builds, ESP builds, and publishing outside the check session.
- Use `bash` for shell snippets. Select Python 3.11 or newer on `PATH` for build-related tooling, and `unset SDKROOT` for
  the kext wrappers. The Markdown link checker can also run with the macOS system Python. Check the interpreter with
  `python3 --version`. [Build host preflight](../tooling/repro/check-host.sh) · [Markdown link checker](../scripts/ci/test-doc-links.py)
- Keep logs in a per-session directory under the ignored `out/`. Capture stdout and stderr and record each check as PASS,
  FAIL, or SKIPPED. For a skip, record the missing input. Keep raw logs and device-specific values local.

```sh
mkdir -p out
R=$(mktemp -d "$PWD/out/host-checks.XXXXXX")
```

Run object builds one at a time and only when the checkout is idle.

## 1. Checkout and shared policy

| Check | Command | Pass |
| --- | --- | --- |
| Host test inventory | `python3 scripts/ci/self-tests.py --list` | Runner prints the inventory. For the current count and tool requirements, see [CI](ci.md#host-test-inventory-2026-11-27). |
| Repository manifests | `python3 scripts/ci/test-repo-manifests.py` | Exit 0. Covers manifests, native kext descriptors and wrapper wiring, patch hygiene and shell syntax. |
| Shared headers | `bash package/include/tests/run.sh --sanitize` | Exit 0. Covers SPMI and SCM locks, multimedia votes, WCN rails and other shared helpers. |
| Boot arguments and guard | `bash tooling/k27/test-piano-bootargs.sh` and `bash tooling/k27/test-piano-guard.sh` | Both exit 0. |
| Idle and suspend policy | `bash tooling/k27/test-piano-pm.sh` | Exit 0. |
| Native kext rule | `python3 tooling/k27/check-native-kexts.py --self-test` | Exit 0 on synthetic accepted and refused descriptors and link logs. |
| Metal bundle paths | `python3 tooling/metal/check-bundle-paths.py --self-test` | Exit 0. |

## 2. Native kext host tests and object builds

For tests without kernel inputs, use the suite entry points in the [CI inventory](ci.md#host-test-inventory-2026-11-27).
The object wrappers below also need the prepared 27.3 tree, its matching relinked kernel, and its matching collection
base. Set `PIANO_K27_TREE` to the prepared clone, `K27_KERNEL` to the kernel printed by `prepare-k27-tree.sh`, and
`KC_BASE` to the 27.3 `kc273-mac17j.bin`. Set `KC_BUILDER=k27/kc-build273-piano.py` for the trial links in the driver
wrappers. Skip the object builds if those inputs are missing. [Kernel preparation](../tooling/k273/prepare-k27-tree.sh) · [Build reference](building.md#kernel-collection-and-staged-userland)

Run the wrappers in the default manifest's order. PianoDwc3's trial collection needs the PianoA830 objects. The list
below covers all **27 native kexts**, including `PianoIR`. Objects go to `out/native-kexts/`, and the PianoDwc3 trial
link uses scratch files under `out/k27/`. [Native kext manifest](../configs/k27-native-kexts.txt) · [Wrapper mapping](../tooling/k27/build-native-image.sh)

```sh
for driver in standin ufs ram-block gop-display piano-a830 piano-backlight piano-dpu \
    piano-dwc3 piano-input piano-keyboard null-ethernet piano-power piano-torch piano-ir \
    piano-camera piano-thermal piano-touch piano-wifi piano-wifi-ethernet piano-audio \
    piano-usbhost piano-video piano-sensors piano-dp piano-bluetooth piano-policy software-aes; do
  if bash "tooling/k27/build-native-$driver.sh" > "$R/driver-$driver.log" 2>&1; then
    printf '%s PASS\n' "$driver"
  else
    printf '%s FAIL\n' "$driver"
  fi
done > "$R/drivers.log"
```

Check each wrapper's exit status in `drivers.log` and its own output. In the PianoDwc3 log, confirm the extra vtable
check ran and reported `0 problem slots`.

## 3. Userland, provenance tables and persistence

| Check | Command | Pass or skip condition |
| --- | --- | --- |
| Userland staging | `python3 tooling/userland/test-stage.py` | Exit 0 on the staging fixtures. The current manifest defines **14 arm64 Mach-Os** across non-planned units, including the script-built `piano-rotated`. [Userland inventory](building.md#kernel-collection-and-staged-userland) |
| Camera tables | `python3 tooling/camera/sensor-tables.py check data/camera` | Exit 0 on the table format and manifest checks. [Camera provenance](../data/camera/README.md) |
| DisplayPort PHY tables | `python3 tooling/dp/dp-phy-tables.py check data/dp` | Exit 0 on the table format and manifest checks. [DP provenance](../data/dp/README.md) |
| Partition safety | `python3 tooling/persist/test-partition-safety.py` | Exit 0 on the GPT and installed-identity fixtures. |
| Data store | `python3 tooling/persist/test-data-store.py` | Exit 0. Skip if the pinned UniXNU checkout supplying `unixnu.bootimg` is unavailable. |
| Persistence replay | `python3 tooling/persist/test-persist.py` | Exit 0. Skip if the saved boot and partition-table fixtures are unavailable. [Local-input skips](../scripts/ci/self-tests.skip) |

## 4. Existing images and records

Select files from one recorded 27.3 build. Set the variables in the table to the matching input paths in your shell.
Skip a check if its inputs are missing. Keep the verifier's full output and exit status in the session log.

| Check | Command | Pass |
| --- | --- | --- |
| RAM images | `python3 tooling/bootimg/verify-ram-images.py "$RAM_BUILD" --reference "$REFERENCE" --fd "$FD" --dtb "$DTB"` | Exit 0 and `PASS: 0 failure(s)` for all images recorded in the build JSON. The default cap is 250,000,000 bytes per image. [Verification details](building.md#build-and-verify) |
| ESP checksum | `shasum -a 256 "$ESP_IMAGE"` | Digest matches the `sha256` in that image's build JSON. |
| RAM window | `python3 tooling/adt/check-ram-window.py --adt "$ADT" --kc "$KC" --fd "$FD"` | Exit 0 and a window consistent with the selected ADT, collection and FD. |
| Native collection log | `python3 tooling/k27/check-native-kexts.py . --kc-log "$KC_LOG"` | Exit 0. The default profile reports 27 native kexts linked. |
| Backup checksums | Run `shasum -a 256 -c SHA256SUMS` from each selected, already accessible backup set. | Every recorded file is `OK`. |

If a console capture already exists for the same build, compare it with the corresponding [qualification record](STATUS.md).
Review only the subsystems and boot arguments enabled in the selected profile. The [November 27 results](results-2026-11-27.md)
include RAM display, audio and IR checks alongside installed observations.

## 5. Links, privacy and working tree

| Check | Command | Pass |
| --- | --- | --- |
| Relative links and driver index | `/usr/bin/python3 scripts/ci/test-doc-links.py` and `/opt/homebrew/bin/python3 scripts/ci/test-doc-links.py` | Both exit 0 and report `0 error(s)` when both interpreters are available. |
| Tracked-tree privacy | `python3 scripts/ci/privacy-scan.py` | `0 hits, 0 refused files`. |
| Committed diff privacy | `python3 scripts/ci/privacy-scan.py --diff "$BASE"` | `0 hits, 0 refused files`, with `BASE` set to the applicable comparison commit. The scanner reads committed additions and commit messages. |
| Working tree | `git status --short` and `git diff --check` | The checks leave the initial tracked status unchanged and report no new whitespace errors. |

Record outcomes in `"$R/SUMMARY.md"` and include the local session directory when handing the results back.

## Controls drawn over a playing video, and the sound that has to survive it

The bilibili report of 2026-12-04 is two-fold: the player's white controls stay invisible until the pointer is moved onto them, and
after a few fullscreen in-and-out toggles the sound stops while the picture keeps moving. The windowed half of both is now a machine
check - `tooling/native/overlay-controls-check.ps1 -Tag overlayNN [-PauseMs 0] [-Fullscreen] [-GlassOff]` stages
`tooling/native/assets/video-overlay-repro.html`, parks the clip so `gop-shot` will take a frame, and grades the red bar
(no `backdrop-filter`) against the green bar (with it) with `tooling/native/overlay-pixels.py`; it passed on both shapes
(`docs/results-2026-12-04-the-page-keeps-its-own-bars-over-the-clip-and-one-long-stream-survives-five-video-windows.md`).
The audio half is `tooling/native/fullscreen-audio-round.ps1`, which runs one long stream through several AVPlayer video windows and
reads `machdep.piano_audio_ledger`; it passed too, so neither failure reproduces without the fullscreen transition itself.

What still needs eyes and a finger, because WebKit will not enter fullscreen without a gesture and this board answers `System Events`
with an Apple event timeout (-1712):

* Open the repro page and enter fullscreen by hand (`ctrl-cmd-f`, or the player's own button), then say whether the white squares and
  the icon rows in both bars are visible with the clip playing, and whether the `-GlassOff` run looks different.
* Open bilibili, play with sound, and toggle fullscreen six times: say the exact toggle count at which the sound stops. Run
  `tooling/native/fullscreen-audio-round.ps1` at the same time and its ledger lines will show whether the kernel was told to stop.
  Both of these are now instruments rather than eyes, with one exception: a page taking the Space for itself (element
  fullscreen) cannot be reached from our own window, because this WebKit hands out no `requestFullscreen` for a `div` at all
  (`docs/results-2026-12-04-a-wkwebview-hands-out-no-requestfullscreen-for-a-div-so-element-fullscreen-needs-the-glass.md`).
  The unattended way is the panel's own frame injection (`machdep.piano_touch_inject`, `package/PianoTouch/TouchInject.h`) on
  a diagnostic set carrying the TEST-ONLY `piano-touch-inject=1`, which presses Safari's own button as a finger; until that set is
  installed, "the white controls inside bilibili's element fullscreen" is the one item here that still needs a person.

## Real fullscreen without a hand (the bilibili report of 2026-12-04)

`tooling/native/daily-checks.ps1 -Tag <set> -Audio -Fullscreen` runs the leg; on its own it is
`tooling/native/fullscreen-leg.ps1 -Tag <set>fs [-GlassOff] [-GlassAB] [-Toggles 6] [-PeriodMs 6000]`. What it settles, per run:

- the window really went in and out of fullscreen (`fs: entered fullscreen ... 1600x1068` / `exited ... 1100x732`,
  `fs: done toggles=N entered=N/2 exited=N/2`) - `piano-fs-loop` asks AppKit, so WebKit's no-gesture rule is out of the way;
- the sound survives the churn: the loop is graded by `machdep.piano_audio_ledger` - one start for this round, and no stop
  before the harness is done. A stop while the window is still churning is the reported bug and it prints the toggle it
  happened at (`this is the reported bug`);
- the presentation cadence a client sees through the transitions (`dl=`, the display link): a dip over the transition frame
  is normal (107-110 against 120-127 at rest), a collapse is the compositor or the panel, not bilibili;
- the page's own chrome over the clip in fullscreen: the shot is graded by `tooling/native/overlay-pixels.py` - red bar with
  no `backdrop-filter`, green bar with it, magenta for the page being present. `-GlassOff` repeats the pair with Reduce
  Transparency on, which is the owner's suggested control for the white controls that only appear under the pointer.

The owner's ear still decides the last question (does the animation *feel* like 120 Hz), but "the sound died at the nth
toggle" and "the bars never reached the panel" are read off the log now, so a set that regresses cannot pass unnoticed.


## A control that is only there sometimes (the pulse leg, 2026-12-04)

"Invisible until the pointer is over them" is a claim about time, not about one frame, so the round is a burst of shots and not a
screenshot. `tooling/native/pulse-controls-check.ps1 -Tag pulseNN [-Fullscreen] [-GlassOff] [-PulseMs 2200] [-Shots 12]` shows three
controls over the playing clip for `PulseMs`, hides them for the same, and lights a solid cyan anchor while they are up; `gop-shot`
takes the burst on the board itself (so phase coverage does not depend on ssh latency) and `tooling/native/pulse-controls.py` folds
the shots into one verdict per treatment:

- **white control (opaque)** - no alpha and no filter, so it answers "does a control the page toggles reach the panel at all";
- **translucent control (alpha .55)** - the same fill through alpha blending, which is how bilibili's bar is painted;
- **translucent control (alpha .55 + blur)** - the glass variant, the owner's suggested suspect.

Each shot's phase comes from the anchor rather than from a timer, and the box positions come off the anchor's own size, so neither
the window's position nor the panel scale has to be assumed. Per treatment the verdict is `OK` (shown in at least 7 of 10 on-phase
shots), `PARTIAL` (in between: it reaches the panel only sometimes, which is a defect and exits non-zero), `FAIL` (the page holds it
up and the panel does not show it) or `UNKNOWN` (too few on-phase shots, so retune `-PulseMs`). `-Fullscreen` runs the same burst with
the window in real fullscreen, which is where bilibili draws its bar; `-GlassOff` runs it again with Reduce Transparency on and puts
the old value back. The reader has its own host test (`python -m unittest discover -s tooling/native/tests -p test_pulse_controls.py`),
so a broken reader cannot let a real round pass.

## Which hop holds the frame during a fullscreen animation (the hop line and the churn ladder)

The owner's "the fullscreen animation is choppy" is a claim about one of four intervals, and the driver already prints all
four every ten seconds of activity (`package/NativeGopDisplay/NativeGopDisplay.cpp:1496-1502`): programmed to the copy thread
taking the job, to the GPU fence passing, to the flip latched, and to jobDoneAction running. `tooling/native/fullscreen-leg.ps1`
now reads those lines off the captured console at the end of a churn and prints one `hops over N reports ... the biggest is <hop>
at P % of the four` line with a conclusion, and `tooling/native/daily-checks.ps1 -Fullscreen` lifts that line into the daily
record next to the animation buckets. The rule is `HopRule`, marked in the leg and fed the driver's own wording as fixtures by
`tooling/native/tests/test-fsleg-grader.ps1`, so if the printed sentence is ever reworded the host test goes red instead of the
board quietly reporting nothing to attribute. It needs a console capture to be running
(`tooling/native/capture-com.ps1 -Resident` writes `logs/usb-console`); without one the line says so by name.

`tooling/native/cadence-ladder.ps1 -Churn [-Toggles 8] [-PeriodMs 4000]` answers the next question without a flash: it runs the
same fullscreen toggling under each live setting (`piano_dpu_clean_skip`, `native_gop_flip_lossless`) and reports, per stage, the
panel's own presentations per second, the harness's client display-link median, the transition p50, WindowServer CPU and the
four-hop split at the end. A stage writes live `machdep` values and the last stage restores direct flips, so the ladder is a
diagnostic to run between passes, never inside one - it would contaminate the very settings the acceptance record describes.
The options a latch-heavy attribution opens up, and what each one risks, are in
[display-flip-animation-fix-options.md](display-flip-animation-fix-options.md).

## The real page's own bar: `control-on-panel-check.ps1` (built 2026-12-04, to be run on the tablet)

The repro page answers "does a translucent control over video reach the panel" (it does, opaque, alpha .55 and alpha .55 + blur,
in a window and in real fullscreen). It cannot answer what bilibili actually does, so this round drives the real page with the
page's own control: `piano-fs-loop -C` clicks the player, the clip parks, the bar goes up on the page's own click handler and
down on its own timer, and the panel is shot in between. `tooling/native/control-box.py` grades the reported control against the
other controls of the same bar (that page draws no bar background at all - measured `background: rgba(0,0,0,0)`,
`backdrop-filter: none` - so comparing an icon against empty space would prove nothing).

    tooling/native/control-on-panel-check.ps1 -Tag ctl01                 # windowed arm, the control condition
    tooling/native/control-on-panel-check.ps1 -Tag ctl01f -Fullscreen    # the arm the owner sees: inside element fullscreen

Read the four printed numbers together: `frame moved` says the two phases really are two phases, `peers moved` says the bar
arrives, `control moved` says the reported icon arrives, and `white in the control box` is the same claim in absolute levels.
`daily-checks.ps1 -Controls` runs both arms and writes `page bar on the panel (window|element fullscreen): PASS|FAIL`, which is
what the acceptance rows `the page raises its own bar on the panel (...)` read.

## The panel's own content: tooling/native/widget-ink.py and tooling/native/tu-debug-ab.ps1

The owner's report of 2026-12-06 is native chrome rather than a web page: the desktop's translucent calendar shows its frosted
plate, its day grid and its "today" circle and no day numbers, and bilibili's control bar stays invisible until the pointer
forces a hover state. `tooling/native/widget-ink.py` turns that into a number: inside a rectangle it compares every pixel with a
16x box-downsample of the same rectangle enlarged back, and calls the pixel ink when a channel differs by more than --threshold.
A wash - what a frosted plate whose content never arrived looks like - scores near zero ink; text and icons score thousands. The
calendar plate of `out/shots/glass-1206-1415.png` measures 2367 ink in x60..240,y160..400 with each day cell contributing 20 to 40
and the digit rows contributing nothing, while the Dock's icons on the same frame all arrived.

    tooling/native/widget-ink.py out/shots/a.png out/shots/b.png --rect 60,160,180,240     # pair: content appeared / no content added
    tooling/native/widget-ink.py --selftest                                                # wash 0 ink, detail 9407 ink

`tooling/native/tu-debug-ab.ps1` asks the one mechanism that plausibly drops exactly this class of draw: Turnip 0007 cleans the
CCU, invalidates UCHE and waits for earlier writes before a draw whose fragment shader reads an input attachment of its own
subpass - what Core Animation's glass, backdrop and vibrancy draws do - but only where the plugin recognises the feedback loop
(docs/drivers/gpu-userspace.md, patch 0007). `sysmem,fbflushall` puts the flush before every draw of those passes and
`sysmem,nofbflush` takes it out, and both are a file (`/private/var/ngpu/debug/tu-debug`), not a reflash. WindowServer reads the
file once when it opens the GPU, so the leg writes it, restarts, settles, shoots the panel with `gop-shot`, pairs the shot against
a baseline rectangle and says which way the ink moved; `-Restore` puts back the value the first leg found. The suite runs both as
`panel-content` and `panel-content-back`. Read the `WindowServer says:` line before believing an arm: it is the one line that
separates "the flush moved" from "the file never reached the process".
