# The acceptance table read thirteen missings because the command channel had died, and the four-hop report had been adding an age of hours

Run on: the Windows agent host and `mac-lan` (the build Mac). Nothing here needed the tablet, and the tablet is the reason
the pass looked like what it did not need: the owner was using its desktop the whole time.

## 1 What was actually wrong with the ul102 acceptance pass

`logs/ul102acc-acceptance.md`, written 15:57, grades 13 rows and every one is `missing`, with `cold1/2/3 exit=1` in the
quotes. That table was not thirteen hardware verdicts. `ssh root@192.168.31.98:2222` answers `Connection refused` now, as it
did for `logs/ctlprobe-ctlpanel.log` at 16:44 (`scp: Connection closed`), while the same host pings in 9-18 ms and the
resident console kept printing healthy heartbeats until 16:25 (PianoTouch frame 8483, battery 91 %, launchd long since
past its milestones). The owner's own report at the same time was a working desktop with Safari. So: kernel and WindowServer
fine, listener gone, and every leg that reaches the board over ssh reporting its own failure. `ababon-fsleg.log` shows the
channel answering normally at 13:09:01, so it died somewhere between 13:10 and 16:44.

`tooling/native/piano-sshd/com.unixnu.piano-sshd.plist` asked for `KeepAlive.SuccessfulExit=false`. `sshd -D` exits 0 when it
is signalled, and that form of KeepAlive treats a zero exit as the job having finished on purpose - so one stray signal
ended the listener for the rest of the boot, and launchd would not bring it back.

Fixed in `dd1b2556`: the wrapper now supervises sshd in a foreground loop that logs each exit code and respawns after 3 s,
and `KeepAlive` is the plain boolean so launchd back-stops the wrapper. Host test
`tooling/native/tests/test_sshd_supervision.py` (6 checks: the boolean rather than the dict, the loop rather than the exec,
the guards that refuse to start a root ssh without `authorized_keys` intact); `sh -n` on the Mac. Not yet run on the tablet.

The fix lives on Data, so it lands without a reseed: `tooling/native/refresh-sshd-job.ps1` stages both files, verifies both
SHA-256 on the board, `sh -n`s the script there, installs, reloads the job, and then proves the point - it sends the
listener SIGTERM and requires a new pid answering ssh again within 66 s. It refuses (rather than reporting a grade) when
nothing answers ssh at all, which is the sentence that was missing this afternoon. It is wired into
`tooling/native/resume-and-accept.ps1` before any grading, which stops with exit 11 instead of producing another all-missing
table.

## 2 The four hops could not be attributed at all

`piano-gpu-swap-report` printed, of 666 reports, 15 whose first hop was `take 7753990783402 us`, and `fHopMaxTake` reached
1.2e16 us. `jobDoneAction()` subtracted `fDeferStart` and each stamp from the previous one, but the three stamps are written
by whichever pass last ran a job (`fHopJob` is set from `fWaitSerial != 0` when a job runs) - so a deferred swap answered by
a job from an earlier request subtracts a newer number from an older one and the unsigned difference is an age in hours.
Every mean over a round was therefore poisoning itself, and the biggest hop was chosen from polluted numbers.

- `package/NativeGopDisplay/NativeGopDisplay.cpp` now grades only a report whose stamps are ordered
  (`fStampTake >= fDeferStart` and so on) and counts the rest in a new `fHopStale`, printed on its own line so the
  existing four-hops line - which `fullscreen-leg.ps1` parses - is unchanged. Built on the Mac:
  `NativeGopDisplay.o` `6a621bea9253632a…` (source `a029eb659667f4a4…`, now byte-identical in `mac-lan`'s tree),
  host suite `ok: 2501 checks, 0 failures`. Not in the installed set: ul105 stays locked for this acceptance pass, and the
  fix is for the next candidate set.
- `fullscreen-leg.ps1`'s hop rule drops any report whose own hop exceeds 120 ms (fourteen periods of this panel) before
  averaging, says how many it dropped, and when every report was impossible says the driver predates `fHopStale` instead of
  reporting "nothing to attribute". `tooling/native/tests/test-fsleg-grader.ps1` feeds it today's real words, including the
  7753990783402 us row, and requires the impossible row to leave the latch attribution where it was.

With the rule in place the honest reading of today's 651 usable reports does not change: fence p50 8.94 ms against
flip-latched p50 4.56 ms, and 563 of 651 reports owned their period at the fence.

## 3 Where the tablet is

Parked in macOS with a live GUI and no listener, so nothing board-side can be graded until it reboots. The unattended chain
is intact: `watch-and-resume.ps1 -Tag ul105wdt` (pid 103712), `resume-and-accept.ps1 -Tag ul105wdt` (135624) and
`chain-ul106.ps1` (91612) are alive and will take the board from fastboot through ul105 and the acceptance suite on their
own. When they next reach macOS, `refresh-sshd-job.ps1` runs before anything is graded, which also puts the listener fix on
Data without touching the seed.
