# The glass answer has a mechanism, and the ul122 source is byte-identical to what the host suite just passed

Two things settled while the board sat parked and no hand was free to press a button.

**Reduce Transparency cannot reach a web page's controls, and that is documented behaviour rather than an unexplained
negative.** `docs/drivers/soft-metal.md` section 11 established the lever: Reduce Transparency makes *AppKit* draw its
visual-effect views opaque, which is why loginwindow and the menu bar stop contributing backdrop layers. WebKit does not
remove a page's own `backdrop-filter` layers when that preference flips - the page has to ask through
`prefers-reduced-transparency`, and bilibili's player does not. So the panel reading of 2026-12-05 04:04
(`3200x2136 changed=6 bbox=(3144,20)-(3156,36)`, six pixels of menu-bar clock) is the whole effect the mechanism allows,
not an instrument that failed to apply the setting. The arm stays in the table as evidence, and the white controls stay
graded where they are measurable: `control alpha coverage:` and the streamed-clip bar arm.

**The collection on the staged ESP is provably the source the host suite passes.** The Mac build tree
(`mac-lan:Codex/upstream-tip`, branch `piano-tip` at `1f475012`) holds the ul122 edits uncommitted, so the comparison was
done by git blob hash rather than by eye: `AudioLive.c` `77e52eea`, `AudioLive.h` `597f9037`, `AudioDsp.cpp` `47609fc8`,
`tests/live_host.c` `655d4427`, `PianoDwc3.cpp` `b8b19a13`, `configs/image-carriers.json` `21101fac` - each one equal to
the blob in this repo at `d6bad888`. What the Mac has that HEAD does not is 13 lines of *older* tooling text
(`set-carriers.ps1`'s earlier `Grade-Carrier` signature, the earlier `no image-side id the board never grades` check,
three one-line variants), all superseded here, none worth rescuing. `package/PianoAudio/tests/run-audio-host.sh` then ran
on those files on the Mac at 07:3x: zero FAIL lines, 17 PASS, `PASS live: 1030388 checks`.
