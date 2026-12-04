# Scripted contacts are panel pixels, so the injection round mirrors nothing (2026-12-04)

The chain that drives Safari's own fullscreen button with the panel's frame injection (`tooling/native/chain-ul106.ps1`) used to
decide whether to mirror the press row from the boot's touch orientation. Two things were wrong with that, and both would have
shown up only on the board.

**The grep never matched.** It looked for `piano-touch-flip X 0, Y 1`, and PianoTouch prints
`PianoTouch: orientation: flip X 0, Y 1 (this unit: Y reversed (PIANO_TOUCH_INVERT_Y=1 at build); panel BOE by gpio100)`
(`package/PianoTouch/PianoTouch.cpp:2360`, the wording in `logs/ul7-boot-peek.log:476`, `logs/ul9-boot.log:432`,
`logs/ul11-hardreset-1.log:1487`). A grep that never matches is not a missing signal, it is a silent default.

**The default it fell back to was the wrong direction.** `machdep.piano_touch_inject` does not put a finger on the sensor. It takes
contacts "in panel pixels (TouchMatrix.h kPanelW x kPanelH)" and plays them "as decoded panel frames"
(`package/PianoTouch/TouchInject.h:9-11`), and `PianoTouch::playInject` (`PianoTouch.cpp:2625-2640`) feeds `injectAt`'s points to
`trackerUpdate` - the same tracker, gestures and multitouch path a decoder frame feeds. The boot's `flipY` exists to correct
*sensor rows* into panel rows; by the time a contact is a panel pixel that correction has already happened, so mirroring a
scripted contact applies it twice and presses `2135 - y`: on a 3200 x 2136 panel, a press aimed at the control bar at 0.9 of the
height lands 149 px from the top instead of at 1986. The injection round would have pressed the top of the player and reported a
refused fullscreen as if the page had refused it.

So `chain-ul106.ps1` now prints the orientation line as evidence and presses without mirroring regardless of it, and it no longer
passes `-FlipY` to `tooling/native/element-fullscreen-round.ps1`. The flag stays on `hid-tap.ps1` and the round for the case it was
written for - a caller that genuinely holds sensor-side coordinates - but nothing on the injection path should set it. If the round
does press the wrong row anyway, the round's own line says where it aimed (`press point: panel x,y of 3200x2136`) and the driver
answers with either `inject: playing N segments` or a refusal that names the reason
(`refused N: a finger is on the panel`, `the display is off or touch is muted`, `a gesture is going on`), which is enough to tell a
wrong row from a blocked injection.

Untouched, and unchanged by this: the flip itself is correct and load-bearing for a real finger - the owner's Y-reversed reports
were closed by it (`docs/results-2026-12-03-a-finger-graded-the-set-that-ships-and-both-axes-came-back-right.md`), and
`daily-checks.ps1` still voids an axis verdict that disagrees with the glass.
