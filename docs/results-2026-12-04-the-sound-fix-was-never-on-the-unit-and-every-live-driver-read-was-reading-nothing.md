# The sound fix was never on the unit, and every live driver read had been reading nothing

Two owner reports from the bilibili session: the sound dies after a few fullscreen transitions ("this was fixed before and
came back"), and the page's white controls stay invisible until the pointer is on them. Both were checked against the unit
before anything was rebuilt, with the two reads that answer them, and the answer to the first is not a relapse.

## 1. The installed PianoAudio predates the guard verdict, so it could not have carried the hold

The driver's live property on the unit right now (ul102-rootuuid, `piano-boot-args=macos`):

    piano-audio-live = "level 9: speaker down (0 starts, 0 periods, 0 with sound, 0 underruns, 0 slips), mic down
    (0 starts, 0 periods); frames offered 0, taken 0, dropped 0; speaker protection not ready (0 starts, 0 fallbacks,
    0 live reads)"

`liveSummary` appends `; guard <state>, quiet holds N` to exactly that string (64ff6576, package/PianoAudio/AudioDsp.cpp), and
this boot's string stops at `0 live reads`. So the kext on the board is older than the verdict line, let alone the charger-blip
hold of 6c0536d0, whose own boot line (`dsp: a charger blip with the channel still up holds the stream ...`) is likewise absent
and whose argument `piano-audio-guard-recover` is not in `kern.bootargs` (1021 characters, read whole). The build record says
the same thing in its own words - 6c0536d0 was committed `built, to be run: no installed set carries this yet`, and ul105,
ul106 and ul109 were all sealed before it. The Mac's build tree did not even have the commit: its `package/PianoAudio` blobs
were the 85b25742 versions, verified against `main` before any of this was concluded.

So the relapse the owner remembers is a fix that was never flashed. Nothing about the earlier fix regressed; it never arrived.

## 2. Every leg that reads the driver live had been reading nothing

`ioreg -n PianoAudio -c PianoAudio -o plane` prints the registry, not the properties: without `-l` the property plane is never
rendered, so the grep returns an empty string. Three legs read the driver that way and printed whatever came back as a verdict
line (`the driver at the stop:`, `live text:`), which is why those lines never carried a guard state - not because the driver
had none to give, but because the read could not return one. Fixed to `ioreg -l -n PianoAudio` in `fullscreen-leg.ps1`,
`element-fullscreen-round.ps1` and `fullscreen-audio-round.ps1`; verified against this boot, where the fixed read returns the
string quoted above and the old one returns nothing.

## 3. A carrier ledger, so a leg cannot grade a fix that is not there

`tooling/native/set-carriers.ps1` asks the unit, per fix, for the line the driver prints (boot console with `log show --last
boot`, or the live property) and for the argument that arms it, and grades `PRESENT / NOT ARMED / NOT CARRIED / READ FAILED /
UNREACHABLE`. READ FAILED is there because of §2: a read that came back without the thing it was supposed to read must not be
allowed to look like an absent fix. The ledger lives in the script and holds the three fixes the open complaints depend on;
`overnight-suite.ps1` runs it before the daily instruments, and `acceptance-summary.ps1` puts three rows above the verdicts
that depend on them, with `not asked for` kept separate from FAIL so an arm nobody installed is not read as a failed fix.
`tests/test-set-carriers.ps1` runs the grader's selftest and pins the ioreg form in all four files, mutation-checked by
putting the blind command back (test exits 1) and restoring it.

Against this boot it reads: `audio-guard-verdict: NOT CARRIED` (from the property itself), `audio-charger-hold: NOT ARMED`,
`damage-copies-off: NOT ARMED`. That is the state of the installed set, recorded rather than assumed.

## 4. What this changes for the two complaints

- Sound: the carrier build is `main`'s PianoAudio into a kernel collection, and the ESP has to arm it with
  `piano-audio-guard-recover=3`. The relink is running on the Mac with the synced blobs (six files verified against `main`
  by `git hash-object`, the ul105 collection kept aside as `kc-k27-native.bin.ul105`), and its PianoAudio build ran the host
  suite green (25 objects). The relink also carries b76fd1c6, which only changes which four-hop reports enter the averages,
  so it cannot move a pixel. Until the new set boots and prints its carrier line, no fullscreen-churn silence on this unit
  says anything about the hold.
- Controls: unchanged suspicion, unchanged arms. The page asks for plain 0.8 white with no `backdrop-filter`, so the glass is
  still an experiment and not a fix; the arm that can actually see a region that is never recomposed is ul109's
  `native-gop-display-damage=0`, and it now has to say so on the panel (`damage-copies-off` above) before any timing is taken.