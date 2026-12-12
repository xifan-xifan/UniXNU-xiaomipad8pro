# 2026-12-12 the display link lands on the third vsync, and the kext is not what waits: a swap is programmed 50 us after it is submitted

`piano-frametime` already records, per frame, `display_link_callback_s, display_link_timestamp_s, target_timestamp_s, cpu_submit_s,
gpu_start_s, gpu_end_s, gpu_completion_callback_s, presented_s, present_callback_seen, gpu_command_status`
(`frame_columns` in every report). Nothing new had to be built to price a present - the answer was in the bands already fetched.

## 1 The gap is a quantum of three vsyncs

Periods between consecutive display-link callbacks, from the full-screen control band (`.shots/ft/control-idle-band/run1.json`,
2323 frames): median **25.008 ms**, and the mode is 25 ms in 1655 of 2230 gaps. At 8.333 ms per vsync on the 120 Hz mode, 25 ms is
exactly three vsyncs; the next modes are 26 and 24 ms and a tail at 17 ms (two vsyncs).

What the client itself costs in the same window: GPU 0.68 ms median, submit to GPU-completion callback 2.81 ms, and
`link timestamp -> cpu_submit` 26.94 ms - the app spends a whole period blocked before it can submit, which is what a client does when
the buffer it wants is not free yet. So the app is not slow; it is waiting.

Asking for more makes it worse. The same window at `--fps 120` (`.shots/ft/fps120-band`, two runs) keeps the median at 24.8 ms, grows
a second mode at 51-52 ms (six vsyncs), and the link cadence *falls* to 29.29 and 31.43 Hz against 37.3 Hz at 60. The quantum is a
pipeline depth, not a rate divisor.

The small-drawable leg adds the matching half of the picture: at 480x320 points the app waits only 15.3 ms between link timestamp and
submit, yet the period is still 26.5 ms. Once the client stops being the one waiting, the link still arrives on the third vsync.

## 2 The wait is not inside NativeGopDisplay's queue

The driver reports its own queue each period. From the resident console capture of the boot that ran the defer0 band
(`logs/usb-console/resident/com-1212-1239.log`, the `1797050316` boot, which carries the same kexts as the installed set):

    NativeGopDisplay: 284 swaps from submit to programmed mean 54 us max 3146 us, 0 unmatched PROGRAMs
    NativeGopDisplay: scheduling: 0 copy wakeups over 20 ms (longest 0 ms), 0 VBL ticks over 20 ms late (latest by 0 ms)

~29 swaps a second reach the DPU within 54 us of being submitted, every PROGRAM matches a submit, no copy wakeup took 20 ms, and no
VBL tick was ever late. Whatever the other two vsyncs are spent on, it is not the kext sitting on the swap.

The release-buffer experiment says where they go. With the callback published the link period doubles to 49.9 ms median - six vsyncs -
and for the drawables that carry a time, GPU completion to the time we hand back is p50 45.3 ms, p90 162 ms (three runs of
`.shots/ft/relbuf-idle-band`, 651-691 stamped frames each). The present lands, and the buffer comes back, several vsyncs after the GPU
was finished with it.

## 3 What follows from that

The chain to shorten is submit, compose, PROGRAM (50 us, not the problem), latch, retire, release, next link callback - the last three
steps are the ones that cost vsyncs. Three of the knobs that touch them are writable at run time on the installed set
(`machdep.piano_dpu_clean_skip`, `machdep.native_gop_fence_deadline`, `machdep.native_gop_fence_watch`), so the next sweep costs no
flash; its result goes below this section rather than into a new file, because it is the same question.

## 4 What this file does not claim

The 45 ms p50 is measured only on the drawables that got a time, which is a 45% subset and not known to be representative - the
unstamped 55% may be faster, slower, or the same. The console evidence comes from a boot of the same kexts with
`native-gop-display-defer=0`, because that is the boot whose resident capture covers a probe window; the installed set's own capture
has logged nothing since 13:00 while the desktop sat idle. And the claim that the three vsyncs are WindowServer's release path is an
inference from the app's blocked `nextDrawable` and the kext's 50 us, not a direct trace of WindowServer.

The knob exists and is free to test, so it was tested: `machdep.native_gop_frame_info_send=0` for two runs of the same daily probe in
the same boot (`/Users/Shared/send0-band`, 1616 and 1803 submits at `voted 160 MHz`) gives link 26.9 and 30.0 Hz against control's
32.4 and 33.3, and `zero_presented_time` stays 1616/1616 and 1803/1803 - the app's `presentedTime` was already zero with the sends on,
so switching the sends off cannot make it worse and does not make the cadence better. Our timestamps are not what paces the app.

That closes the two open questions of section 3 in the same direction: the kext is not waiting, and it is not misleading. What is left
between the app and 120 Hz is the app's own park in `nextDrawable` - 45 ms, three vsyncs, with three backing surfaces available and
the panel accepting new surfaces at 21.6 Hz - and the next number worth having is the length of that park measured directly, by
stamping the moment `nextDrawable` returns separately from the moment the command buffer is committed.
