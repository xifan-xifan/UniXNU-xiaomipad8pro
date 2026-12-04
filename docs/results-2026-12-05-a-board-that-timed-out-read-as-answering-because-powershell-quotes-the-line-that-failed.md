# A board that timed out read as answering, because PowerShell quotes the line that failed

Every "is the tablet there?" loop in `tooling/native` asked it with `echo UP` (or `echo up`) and tested the read with
`-match 'UP'`. PowerShell's `-match` is case-insensitive, and when ssh fails PowerShell writes an ErrorRecord whose display
text includes the source line that failed - which contains the word being looked for. So the failure message always contains
its own success token, and a board that never answered was "answering". Probed on this host, verbatim:

```
raw=[ssh : ssh: connect to host 192.168.31.98 port 2222: Connection timed out
     At D:\Temp\probe.ps1:3 char:8
     + $r = ((ssh @SSH 'root@192.168.31.98' 'echo UP' 2>&1) | Out-String) -r
       + CategoryInfo : NotSpecified: (ssh: connect to...ction timed out:String) [], RemoteException ...]
match=True
```

## What that cost

Eighteen committed scripts asked the question that way, including these that matter for unattended rounds:

* `esp-write-round.ps1`'s `Wait-Board` - so `FAIL-4 board did not come back` was unreachable, and phase 4 could go on to read
  a marker from a board that is not there.
* `set-carriers.ps1`'s `$up` - so `UNREACHABLE` was unreachable; an empty read was graded as a verdict instead of refused.
  (The `proof` and control-line guards added on 2026-12-04 are what stopped those empty reads from being reported as
  "the fix is missing", which is the only reason this did not already poison a table.)
* `daytime-audio-legs.ps1`, `chain-damage-ab.ps1`, `resume-and-accept.ps1`, `console-witness.ps1`, `stall-witness.ps1`,
  `park-hunt.ps1`, `hop-report.ps1`, `reboot-mode-probe.ps1` and the resume scripts would wait for a board, "see" it, and run
  legs against nothing.

## The fix

`tooling/native/board-up.ps1` (new) holds one ask and one predicate. The marker is assembled by the board's own shell
(`printf "PO%s\n" NG`), so the word `PONG` never appears in anything the PC sends and cannot come back in echoed source -
the same trick as maint-session's `__PIANO_DONE_<n>__` receipt. Nineteen scripts now dot-source it (eighteen converted here, plus the new chain); `tooling/native/ws-crash-probe.ps1`
keeps its own `'^up$'`, which is anchored and cannot match an echoed line.

`tooling/native/tests/test-board-up.ps1` grades the predicate with the real failure text, refuses prose and prefixed markers,
and pins the drift: no script may ask the board a word its own error message repeats, and any script using the shared ask must
load it. It caught the fix's own doc comment on the first run.

`chain-after-write.ps1` (new, also in this change) is what was missing after `flash-on-arrival`: it waits for the write
round's own `done` line (newer than the chain, so a stale log cannot authorise a pass), waits for the board, runs
`overnight-suite`, then `acceptance-summary`, and hands the sound legs to `daytime-audio-legs`. Both waits were exercised
against a fixture, and with this fix the chain correctly reports `board not answering yet` instead of starting the pass on a
dead wire - which is the branch that used to be fiction.

## One more thing the image check turned up

`ul106-touchinject.img` is `MISSING` both audio-guard needles (it is built on the ul105 payload). So
`chain-ul106.ps1`, which writes that set to unlock the panel-injection round, would grade the element-fullscreen legs against
a PianoAudio that cannot name a side. It must not run until an injection ADT is rebuilt on the current payload; the acceptance
table's injection void (a boot with `piano-touch-inject` on fails the touch axis) is the only thing that currently keeps that
round from producing a mute verdict.
