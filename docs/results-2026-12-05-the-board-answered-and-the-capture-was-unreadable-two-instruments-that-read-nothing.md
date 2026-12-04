# 2026-12-05 02:20: two instruments that read nothing, and what the owner's two complaints are now graded by

## 1. The board was answering and the chain could not hear it

`ul113-budget.img` (`9f0af413...`) was written and verified while nobody was awake: ESP written, read back through `/dev/sda37`
and `/dev/sda` as the same digest, `esp-check` clean, Data store header still the recorded seed `b2583ea517732505` bound to LBA
117735999, maintenance image out through ABL, rebooted into macOS (`logs\ul113-flash.log`). What stopped the round afterwards
was not the tablet. Its own log says it all, once a minute for nine minutes:

    02:04:30 | wait-board: 24 tries, the board said: PONGn
    ...
    02:11:30 | FAIL-4 board did not come back

The shared marker ask was `printf "PO%s\n" NG`. Bash copes with it, ssh copes with it, and Windows PowerShell 5.1 - which is
what every one of these rounds is launched with - rebuilds the native command line itself, drops the quotes around `PO%s\n`, and
the board receives `PO%sn`. The board printed `PONGn`, `-match '(?m)^PONG\s*$'` refused it, and every `Up`, `Answers` and
`Wait-Board` in the tree was blind at once. Same failure the shared ask exists to prevent, moved from the way in to the way out.
The ask is now `printf PO%s NG; echo`: no quotes and no backslash for any layer to eat, and the word PONG still never appears in
what we send. `test-board-up.ps1` feeds the ask through a real 5.1 process into a program that prints its own argument, so this
is pinned without a tablet (commit 9b18ce38).

Consequences, all of them now measured rather than assumed: the arrival round stopped at FAIL-4, so no `done` line, so the
post-write chain never started. The ESP is written and the board is in macOS, so the pass was restarted by hand
(`logs\ul113acc-manual.log`): carriers, then `overnight-suite -Prefix ul113acc`, then `acceptance-summary`, then
`daytime-audio-legs`. Cold boot 1 was already writing its marker and rebooting at 02:15.

## 2. The carrier ledger could not read the capture it was told to read

    console capture logs\usb-console\resident\com-1205-0136.log read: 0 characters
    carrier audio-charger-hold: NOT ARMED | ... whatever the code says

against a 1.5 MB capture covering exactly this boot. `[IO.File]::ReadAllText` opens with `share=Read`, and the resident writer
still holds `Write`; measured on the live segment, `ReadAllText` and `Open(share=Read)` are both refused while
`Open(access=Read, share=ReadWrite)` returns the whole file. The reader in `set-carriers.ps1` now asks for the share the writer
declared and retries across a supervisor rotation, and reads 1,579,219 characters from that same segment (commit f13d5716).
Until that fix, every boot-log carrier read against a *live* resident capture had been grading nothing, which is the same class of
silent-empty-read the ledger was written to refuse.

## 3. What the two complaints are graded by, and what is not yet answered

Neither of the owner's reports is a relapse of something already fixed. The set that first carried the charger-blip hold landed
only at 23:06 on 2026-12-04, and the whole-frame recomposition arm (`native-gop-display-damage=0`) is on hardware for the first
time in ul113. What measures them now:

* sound after a few fullscreen transitions - `fullscreen-leg.ps1` brackets its churn with two reads of the driver's own
  `piano-audio-live` (periods, periods with sound, underruns, slips, dropped frames) and prints its verdict as `audio feed:`,
  which the daily pass lifts and `acceptance-summary` grades as `the driver keeps feeding the speaker through the churn`. The
  periods-with-sound delta separates "our worker stopped being fed" from "the page let go of its stream", which no ledger read
  could do and which is why the glass argument kept coming back. Underruns and slips are quoted, not judged (commit 9a229f20).
* controls invisible until the pointer is on them - the recomposition arm is in the installed set (its carrier row is
  `damage-copies-off`), and the owner's own glass suggestion is measured as an arm rather than argued: the second shift used to
  re-run six of the daily switches, so `-GlassAB`, `-Backdrop` and `-FenceAB` have never once run against an installed set,
  because every set is written at night and the morning shift dropped exactly those arms. It now asks for all ten, and
  `test-checklist-wired.ps1` pins both shifts against the switch list.

## 4. Not measured on hardware, still open

Nothing in this file was verified on the unit beyond the carrier and boot reads quoted above: the suite is running now and its
audio legs wait for the 09:00-22:00 window. The element-fullscreen round on the reported page still needs the injection set
(`ul114-touchinject.img`), and it has to come after the daily pass on ul113 rather than during it.
