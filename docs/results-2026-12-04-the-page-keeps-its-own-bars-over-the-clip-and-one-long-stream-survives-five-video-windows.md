# The page keeps its own bars over the clip, and one long stream survives five video windows (2026-12-04)

The owner reported two things about the installed set (ul96-restartword, k27 0078) on the morning of 2026-12-04: the bilibili
fullscreen animation is heavy and after a few fullscreen in-and-out toggles the sound disappears while the picture keeps moving,
and the player's white controls stay invisible until the pointer is moved onto them. The second was suspected to be the glass
(translucency) effect. Both were measured without anyone at the glass; the measurements are in `logs/overlay0[3-5]-overlay.log`
and `logs/churn0[5-8]-churn.log`.

## A page's own chrome does reach the panel over a clip

`tooling/native/assets/video-overlay-repro.html` now draws three fiducials: a solid red bar along the top of the clip (no
`backdrop-filter`), a green bar along its bottom (`backdrop-filter: blur(10px)`), and a magenta status line. `gop-shot` reads the
panel and `tooling/native/overlay-pixels.py` grades the biggest solid block of each colour, so a wallpaper or a Dock icon cannot
masquerade as a bar.

    shot 3200x2136 sampled every 2 px
    fiducial magenta status line               1010 sampled px
    fiducial red bar (no backdrop-filter)     56013 sampled px, biggest solid block 848x38 (area 16112) at x 808 y 402
    fiducial green bar (backdrop-filter)      65661 sampled px, biggest solid block 848x40 (area 16960) at x 808 y 1286
    verdict: PASS - both bars are on the panel over the clip (red 16112, green 16960, ratio 1.05)

Three rounds: the clip parked on a frame (`overlay03`), the clip playing (`overlay04`, `-PauseMs 0`) and the page asked to be
in fullscreen (`overlay05`, `-Fullscreen -PauseMs 12000`). All three put the same two blocks at the same place, and overlay05's
blocks are byte-for-byte where the windowed rounds put them - the window never went fullscreen, which is the gesture refusal
described below rather than a different composition. So over a playing clip the compositor does draw the page's layers, the
`backdrop-filter` layer included. Turning the system's translucency
off therefore has nothing to fix in this configuration, and `-GlassOff` is kept for the round described below rather than run blind.

## The reported case needs a real fullscreen transition, and that needs a finger

WebKit refuses `requestFullscreen()` without a user gesture, so the page's `?fullscreen=1` and `?toggle=<ms>` modes cannot drive
the transition by themselves: the status line is asked to say `fullscreen refused <name>` instead. The alternative driver,
`System Events` keystroke `ctrl-cmd-f`, did not answer either -

    61:109: execution error: "System Events" 遇到一个错误：AppleEvent已超时。 (-1712)

at 10:2x, which also means the Apple event path is not usable for unattended UI work on this boot. The installed set carries no
touch-injection OID either (`sysctl -a | grep -o machdep.piano[a-z_]* | sort` lists 51 piano OIDs and none of them belong to the
touch driver), so the injector lives only in the diagnostic RAM image. Fullscreen visibility of bilibili's controls is therefore
an attended check; `docs/host-checklist.md` carries it.

## One long stream through five video windows keeps its sound

`tooling/native/fullscreen-audio-round.ps1` grades the audio half the way the kernel sees it: a single long stream (a spoken
sample measured with `afinfo`) runs while real AVPlayer video windows open and close, and the ledger decides. A stop record that
lands while the sample is still playing is the reported silence with a moving picture.

    10:34:38 | ledger clock at the start: newest record at 3829410 ms; gain 231
    10:34:52 | window 1 (t+14s): probe [probe: end played=4.00 s of 30.00 s wall=6.04 s stalls=0 rate=0.66] ledger 1 (starts 1 stops 0) stream process alive 16470
    10:35:21 | window 3 (t+42s): ... ledger 2 (starts 1 stops 1) stream process gone
    last four records (seq/event/ms): 241/2/3847997 242/3/3880933

The stream opened at 3847997 ms and came down at 3880933 ms: 32.9 s of unbroken output across five video windows, and the stop
record followed the sample's own end rather than anticipating it. A repeat at 10:36 (churn08) reproduced it: 3939231 to 3972162,
four windows, same shape. Video-window churn on its own does not take the sound away, so the missing ingredient stays the
fullscreen transition, and that is the same thing the display check is waiting on.

## What this round cost in harness bugs

Three of them, all now fixed, each of which had produced a confident wrong verdict:

* `Board` joins the remote lines with spaces, so splitting the ledger on newlines yielded one long string and threw every
  record away. The old 7c leg measured "a gap of about 28 s between running records" this way, and its records were `AlRefill`
  events at that - which only fire when a returned period came up short. A long gap between two of them is quiet water, not a stall.
* The ledger ring is circular, so its printed order is not its age order; the baseline is the largest `ms` across the rows.
* The baseline has to be taken after the stray `afplay` loops are cleared, or the killed stream's own stop record is read as this
  round's failure. That is what made churn02 through churn06 report a silence that had not happened.
