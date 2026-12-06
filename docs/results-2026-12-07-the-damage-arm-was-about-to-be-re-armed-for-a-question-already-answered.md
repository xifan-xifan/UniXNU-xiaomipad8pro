# The whole-frame arm was about to be re-armed for a question that was already answered (2026-12-07 04:2x)

Two owner reports are still open on the installed set: bilibili's white player controls stay invisible until the pointer is
on them, and the desktop calendar plate shows only ChronoCore's placeholder art. The obvious next move was a diagnostic set
with `native-gop-display-damage=0`, because with it the driver composes every frame whole and a control whose region is never
recomposed would then appear. `out/persistent/ul142-damage0.img` was built that way from the installed record
(`68e893a8fbe441c5974cae8ecbab8ef635b7f0c0186a094021737e02cc5d7caa`, macos entry, payload byte for byte, store bound to
`linux_data` LBA 117735999-124027647 with seed `b2583ea517732505`, ADT tail carrying the argument) and copied to the flashing
host with a matching SHA-256.

`tooling/native/esp-write-round.ps1` phase 0 refused it before touching the cable: `check-daily-args.py` exits 1 with
`MISSING native-gop-display-damage`, because that name with that value is in the profile's **forbidden** list, and the list's
own reason is a measured round: `docs/results-2026-12-05-with-damage-copies-off-every-frame-is-composed-whole-so-the-white-bar-is-not-the-display-path.md`
ran the arm and the controls stayed invisible with the arm on and off. An inherited `0` was called "a slower line bought for
nothing" when `ul123-flipfast` dropped it. So the write was abandoned, `ul142-damage0.img` and its record were deleted, and no
boot of that set happened. Two things were wrong before the build was even allowed to exist:

- `acceptance-summary.ps1` still advertised the carrier `damage-copies-off` as "the one suspect for controls that only show
  under the pointer". The carrier answers a different question (did this code travel into the image), which is why it reads
  CARRIED in every set; the suspect wording came from before the round that settled it. It now says what it grades, and
  `configs/image-carriers.json` says the same for its `answers` field.
- nothing in the tooling stopped a build whose only change is a forbidden argument. `check-daily-args.py` does refuse it, but
  only the write round reads it; `build-k273-esp.py` happily produced the image first. The cheap fix belongs to the builder and
  is not done here: it would need the profile's forbidden list rather than a second copy of the rule.

What the two open rows actually point at, as recorded since: the plate has no content host because
`CalendarWidgetExtension` never runs (`tooling/native/widget-host-check.ps1 -Fix` starts `seserviced` and restarts `chronod`
and the extension stays at zero: `logs/ul142fix1-widget-host.log`, 03:26), and the web control bar is a supply question on a
set whose GPU sandbox door only opened with `sheng-gpu-addon=1`
(`docs/results-2026-12-06-the-gpu-sandbox-was-the-one-door-between-safari-and-the-adreno.md`). The `overlay-controls-check.ps1
-Backdrop` leg that would grade the second one has graded UNKNOWN twice because the fixture's two thin tints never reach the
shot (`logs/ul141-overlay.log` 00:19, `logs/ul141b-overlay.log` 01:29), so the measurement, not the display path, is the next
thing to fix.
