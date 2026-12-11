# 2026-12-12 - every ink primitive reaches the panel on the installed line; the quiet page was hiding them

The owner-visible fault: bilibili's white controls (sound, settings, fullscreen, wide) are invisible until the pointer moves
onto them, and the desktop calendar and weather plates show nothing. The standing explanation was that mask-image had never
been graded on the installed line, because every capture attempt came back source=boot and unreadable. That explanation is
now closed, and so is the capture problem behind it.

Why the shots were black: the panel is handed back to the boot framebuffer whenever the compositor stops latching frames, so
a shot taken a second after the page settled reads the boot frame and the grader reports the grid as unreadable. The fix is
to make the page keep painting (#live in ink-ladder.html and icon-ladder.html, a 22 px bar in the 40 px band outside the
graded frame) and to mark the machine user-active while shooting, with the leg retrying until gop-shot answers source=flip.
A shot that never became live now stops with its own exit code 4 instead of borrowing the grader's "unreadable", so an
ungraded primitive family can no longer be read as a failed one (f49aab3b, e8a5107d).

Measured on ul237 after a cold boot (out/shots/ul237-ladder-*.png, out/shots/ul237-icon-*.png; the live flip target arrived
on the first try in every leg):

    ink-ladder   all 15 primitives reach the panel, including cell 10 mask-image (max 255, ink 8448, the gradient fading as
                 designed against cell 1's 16384) and cell 11 backdrop-filter (ink 12544)
    icon-ladder  all 12 bilibili control mechanisms reach the panel, including the composite "bili full" (max 204, ink 586
                 above the 300 floor)

So the paint path is not what hides those controls, and vibrancy was already excluded on 2026-12-11. What is left, in the
order worth testing: the layer the player composites its controls into over the hardware video plane (the tool for that
question is tooling/native/overlay-controls-check.ps1), then the resting opacity the site asks WindowServer for.

The widget plate, from the same boot (out/shots/m1212c5-wh-desktop.png): CalendarWidgetExtension runs at login (calendar=1)
and the calendar plate shows a real month grid with today highlighted. Two findings about the measurement itself. The ink
count cannot tell rendered content from the cached snapshot - 4323 with the extension alive, 4285 with it dead, and the plate
pixels differ by a mean of 0.93/255, because the plate keeps showing the last timeline - so "extension alive and ink above
the floor" is not proof that content is arriving, and the placeholder baseline quoted in the tool (2367) is stale for this
desktop. The plate below the calendar is an empty rounded rect carrying a 处理完 label (out/shots/plate-left-widget.png),
which is the widget whose content never arrives; naming that extension is the next question.

The leg's own -Fix was destructive while it measured: pkill -x chronod took the running CalendarWidgetExtension from
calendar=1 to calendar=0 and it had not returned nine minutes later, which turned a plate that could be measured into one
that could not. tooling/native/widget-host-check.ps1 now leaves a live chain alone, and when it does restart chronod it waits
for the extension to come back before grading anything (8cf22079).

Cold-boot bookkeeping for the night, on ul237 with the fixed restart grader: m1212c1 shutdown PASS, m1212c2 detached PASS,
m1212c4 shell PASS, m1212c5 shutdown PASS, each with its marker read back and its boot epoch advanced. m1212c3 failed only
because the shell door typed /sbin/shutdown at COM5, which is PianoDwc3's kernel monitor and has no shutdown command; that
door now uses the user-pipe root shell (c444f36c).

Not done: the 100 ms no-frame window in the fullscreen transition, which is why the transition still looks bad, and the
hygiene of these legs - ink-ladder-check.ps1 leaves Safari pointing at the page file it deletes, so the next leg opens a tab
that says 打开页面失败.
