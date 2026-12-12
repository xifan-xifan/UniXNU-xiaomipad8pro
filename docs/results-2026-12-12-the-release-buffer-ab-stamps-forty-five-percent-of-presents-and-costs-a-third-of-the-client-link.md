# 2026-12-12 the release-buffer A/B: the callback stamps 45% of presents and costs a third of the client link, so the 37.5 Hz of the earlier file was the control condition

[results-2026-12-12-the-release-buffer-callback-with-the-direct-route-raises-the-client-link-to-37-5-hz-and-1710-of-2250-frames-now-carry-a-time.md](results-2026-12-12-the-release-buffer-callback-with-the-direct-route-raises-the-client-link-to-37-5-hz-and-1710-of-2250-frames-now-carry-a-time.md)
compared the treatment against a boot of a *different* kext build (ul243-vbl), and read the cadence difference as the argument's
doing. This is the matched pair: the same kexts of `05f30aa0` and the same daily arguments on both sides, one argument apart.

## 1 The pair

| side | ESP | `native-gop-relbuf-direct` | installed | first boot |
| --- | --- | --- | --- | --- |
| control | `ul245-control.img` `258c212e…` | absent | 11:43 by `-Tag ul246-control` | `1797047024` 11:43:44 |
| treatment | `ul244-relbuf.img` `03e44c34…` | `=1` | 12:04 by `-Tag ul247-relbuf-back` | `1797048273` 12:04:33 |

Both rounds answered `live args: MATCH`; `ioreg -rc NativeGopDisplay` on the control answers 0 `SupportRelbufInfoCb` and on the
treatment 1, so the only difference a measurement can see is the published release-buffer callback.

The desktop was brought to the same state on both sides before the runs: `pkill -x Safari`, `pkill -9 -f WebKit.WebContent`,
25 s to settle. After the first control round the board had relaunched Safari with the two Bilibili tabs the owner left open, and
that set is kept here as the load confounder rather than thrown away.

    sh /Users/Shared/presentation-band.sh 3 <label>       three 60 s probe windows, gui/501 LaunchAgent
    python3 tooling/native/presentation-band/presentation-band.py CONTROL TREATMENT

## 2 The idle pair, which is the measurement

Spread within each set is at or under the 6% run-to-run precision, so these are comparable run by run. Both sides voted 160 MHz
with `why=demand`, which docs/drivers/gpu-dvfs-thermal.md:346 defines as the voted level being below the cap - the ceilings the
governor allowed (1050 control, 1100 treatment) never bound, and the tool bands these runs by the vote rather than by the ceiling.

| 60 s window | control, 3 runs | treatment, 3 runs |
| --- | --- | --- |
| submitted = GPU completed, errors | 2322 / 2211 / 2180, 0 | 1533 / 1503 / 1524, 0 |
| spread on submitted | 6% | 2% |
| presents with no presentation time | 100.0% / 100.0% / 100.0% (spread 0%) | 54.9% / 55.9% / 54.5% (spread 3%) |
| client link-target cadence | 38.72 / 36.86 / 36.34 Hz | 25.57 / 25.06 / 25.41 Hz |
| panel latches | 37.19 / 35.42 / 35.01 Hz | 11.81 / 11.44 / 11.88 Hz |

Means: submissions 37.3/s against 25.3/s, client link 37.3 Hz against 25.3 Hz, panel latches 35.9 Hz against 11.7 Hz, presents
without a time 100.0% against 55.1%.

Two things follow, and only the first was expected.

- The callback does what it was built to do. With it absent, no drawable ever carries a presentation time - 100.0% in all three
  runs, spread 0%, which is the same wall the earlier file met as `1981 of 1981`. With it present, 45% of drawables carry one.
- Publishing it costs cadence. The client link drops 37.3 -> 25.3 Hz, and the panel latch count drops further, 35.9 -> 11.7 Hz,
  which is the first time this session has seen the link and the panel disagree by a factor of two: presents keep being handed over
  at 25 Hz while the panel latches less than half of them.

## 3 What the earlier file said, and what this replaces

That file's table read `client link-target cadence 33.02 Hz -> 37.53 Hz` across two different kext builds. In this pair the 37 Hz
figure belongs to the side *without* the argument, so the lift was not the argument's; the argument moves the link the other way.
Its other row, `completions with presentedTime = 0 1981 of 1981 -> 540 of 2250`, stands: the control reproduces the 100% figure.

The confounded set from the same morning (Safari restored, Bilibili playing) points the same way: control submitted 1894 / 2072 /
1804 with the link at 31.58 / 34.55 / 30.06 Hz, treatment 1448 / 1255 / 1281 at 24.14 / 20.93 / 21.37 Hz. Lower load, lower link,
same direction as the clean pair, and both of those sets carried a present rate above what the treatment reached at idle.

## 4 Decisions taken from this

- `native-gop-relbuf-direct` does not go into the daily set. It was owed a decision, and the answer is no: the timestamps it buys
  are an instrument, and the price is a third of the client link and two thirds of the panel latches on an idle desktop.
- The installed set goes back to `ul245-control.img`, which is the same kext code with the callback unpublished, and is the faster
  of the two by every cadence in the table.
- The next question is where the cost is paid. A callback that exists should not have to slow the swap, so the candidate is our own
  release-buffer path making the scanout wait for the client to release, which is checkable in `NativeGopDisplay` without another
  pair of images: the 25 Hz link against 11.7 Hz latches is the symptom to chase.

## 5 What this file does not claim

Nothing here was measured with a fullscreen transition or a Bilibili clip on either side, and no leg graded sound. The panel-latch
collapse under the callback is measured, not explained. The 45% of drawables that do get a time are not known to be the same 45% in
every window, and `piano-frametime` still counts a presented time of 0 as absent whether or not the frame reached the panel.


## 6 After the board went back to the control, the range is wider than the first set looked

`ul245-control.img` went back on at 12:24 (`-Tag ul248-control-daily`, first boot `1797049510` 12:25:10, `live args: MATCH`,
`ioreg -rc NativeGopDisplay` answers 0). Two runs with the desktop idle gave unreal 100.0% both, submitted 1945 and 2000,
client link 32.43 and 33.33 Hz, panel latches 21.63 and 23.81 Hz.

So across five idle runs of the control the latch count ranges 21.6 to 37.2 Hz, wider than the three-run set in section 2
suggested, and the seven treatment runs range 5.9 to 13.2 Hz. The two ranges do not overlap and every treatment run sits below
every control run, so the direction is firm; the size should be read as a range, roughly a halving to a third, not as 35.9 to 11.7.
The submission and link columns carry the same direction with tighter spread (control 32.4 to 38.7 Hz, treatment 21.0 to 26.1 Hz),
and the `unreal` column does not move at all: 100.0% on eight control runs, 50 to 72% on seven treatment runs.
