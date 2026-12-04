# This unit has no `piano-audio-sleep`, so the mute latch is not it, and two reads name what is

The previous file (`docs/results-2026-12-04-the-page-asks-for-0-8-white-with-no-backdrop-filter-and-our-own-mute-latch-never-lets-go.md`)
left the reported silence open between two explanations and offered the driver's fail-safe mute as one of them. On this unit that
branch is closed by the boot line, and what closes it is worth writing down because the sign it told the reader to look for does
not exist here.

## 1. The latch is unreachable while `piano-audio-sleep` is absent

`grep -a -o "piano-[a-z0-9-]*=[0-9a-zA-Zx]*" out/adt/piano-k27-ul96identity.adt` on the build Mac lists `piano-audio=9` and no
`piano-audio-sleep`, so `gArgs.sleep` is its default 0 (`package/PianoAudio/AudioDsp.cpp:81`). The only PM join is behind
`gArgs.sleep == 1 && gArgs.level >= 8` (`package/PianoAudio/PianoAudio.cpp:357`): without it `fJoined` stays false and
`setPowerState` returns `kIOPMAckImplied` at `:396` before it can reach `piano_audio_power_request`, so `audio_live_sleep`,
`audio_live_parked` and `audio_live_sleep_fail` are never called and `sleep_failed` cannot be set. The readiness key behaves the
same way: `piano-audio-sleep-ready` is published only from `piano_audio_power_ready` (`:382-391`), which returns unless
`readyGate` exists, which is that same `gArgs.sleep == 1`. **A missing `piano-audio-sleep-ready` on this boot therefore means the
contract was never armed, not that it failed** - the previous file's third sign has to be read that way here.

## 2. What is still reachable, and the two reads that separate it

The guard quiet is. `l->held = g == AdgWait` (`package/PianoAudio/AudioLive.c:1970`) comes from PianoPower asking for quiet, and
while it holds, starting the speaker path is refused outright (`:1370`, and the reason text at `:1338`). That path needs no sleep,
arrives from the power/ADSP side rather than from the app, and looks exactly like the owner's report: the picture keeps moving and
the sound is gone for the rest of the boot. The two arms are separated by whether macOS asked for the stream back:

    ledger record after the stop, plus spk_state   -> ours if a start came and the driver kept refusing it
    no start record after the stop                 -> the page or CoreAudio never reopened the stream

Neither read is in the legs today, so both audio legs now carry them: `tooling/native/fullscreen-audio-round.ps1` and
`tooling/native/element-fullscreen-round.ps1` print `live text:` (`piano-audio-live`: level, speaker state, starts, sound periods,
underruns, mic, frames offered/taken/dropped) and `guard:` (the boot's own `live: dsp: PianoPower asks for quiet` / `quiet over`
lines, `AudioLive.c:1972`). In the audio round the guard read is taken **inside** the branch that fails, so the round that catches
the silence also names which side of the line it was on; nothing here changes the driver.
