# 2026-12-08 midday - the console answers with its own backlog, and our power handover cancels level 7's join

Two blockers recorded in the last handoff are closed by reading rather than by writing, and the network gap has a
named cause instead of a missing AP.

## The channel: the kernel monitor keeps the early lines

The boot-line capture problem (a round that cannot see levels 4-7 because the gadget enumerates late) does not need a
reboot planned around it: the console monitor answers `log` with the ring buffer it already holds. Asking it on a
board that had been up four minutes returned the ladder from `+5613 ms` onward, including the lines no capture had
ever caught. Send it through the resident capture so the ports never change hands:

    tooling/native/piano-console.ps1 -Port COM5 -Line log -NoReply

Two facts about the capture itself, learned while it silently captured nothing: a `-Resident -Supervised` run writes
`logs/usb-console/resident/com-MMDD-HHMM.log` and ignores `-OutFile`, and a `.busy` marker whose owner is alive makes
it stand down, so a killed round silences the resident until its marker ages out (`Resolve-PauseYield`,
`tooling/native/capture-com.ps1:32`).

## The session: auto-login is up, so the login question is closed

`who` on this boot reads `piano console`, and `loginwindow` (164), `Dock` (4152), `Finder` (4157) run as piano. The
handoff's login chain (SecurityAgent, `ACMTRM: waitForSEPEndpoint: timed out waiting for AppleSEPManager`, ACM
0xe00002d7) is behind us; the ACMTRM timeout still repeats in the console but no longer gates the desktop. The
in-session `screencapture` still fails with `could not create image from display`, so a frame of the desktop is not
yet a thing the host can read.

## The join is cancelled by our own power handover, not by the access point

Level 7 ran once, from the profile file, and got as far as the peer:

    step 701 waiting for the join profile        [+5673 ms]   the join profile was handed over after 3 ms
    step 702 the network                        [+5676 ms]   entry 3 of the scan list, 2 access point(s) carry the name
    level 7: candidate 1 of 2: 2.4 GHz, 2412 MHz channel 1, signal -47 dBm
    level 7: its elements: ... RSN (group 4, pairwise 0x10, key management 0x4)   (WPA2-PSK/CCMP, as the profile says)
    step 704 the station's parameters           [+5682 ms]
    step 705 the peer                           [+5904 ms]
    PianoWifi80211: PianoWifiAirportdAvailabilityV1 adopted pid 190 via GET19
    PianoWifi: PianoWifiPowerLifecycleV1 request on serial 0: power 1, join 1, cycle 0
    step 715: the teardown                      [+5926 ms]   step 717: stopped   (noauth, noassoc)

Twenty-two ms separate the peer from the teardown, and the reason is ours: `PianoWifi.cpp:4676` reads
`alreadyNative = gJoinRequest.nativeOwner` and `:4686` runs `if (!alreadyNative || OFF) gJoinRequest.cancel()`. A join
taken from the profile file is not the native owner (that is what `piano-wifi-native-boot=0` buys), so any power ON
cancels it - and `piano-wifi-controls` performs a raw power ON once per console login
(`docs/drivers/wifi-menu.md:729`), which is exactly what arrives between the two steps.

Everything downstream reads as a consequence rather than a cause: `machdep.piano_wifi_tx_stats` shows
`submitted=0 completed=0 acked=0 not_acked=0`, `dp_state` shows `dp_irqs=43342 empty_irq_turns=43331` with `tcl0` at
zero submits, and `ends` counts `noassoc 1 ... noauth gen 1`. The access point was never asked.

Level 7 does not try again on this boot, and a run-time radio cycle does not restart the ladder:
`networksetup -setairportpower en0 off` then `on` printed a second `request on serial 0` with the serial unchanged and
left the ladder stopped.

## The experiment that follows from it, with no rebuilt kext

`piano-wifi-delay=N` sleeps at the ladder's own start (`PianoWifi.cpp:9285`, capped at 600 s), so the whole ladder -
level 6's scan and level 7's join included - begins after login and after the one-time controls handover. The boot-arg
change to try is `piano-wifi-delay=90` added to the installed ADT, nothing else.

## GPU: the card answers, the flips do not arrive

On this boot `Users/Shared/piano-metal-devices` reports the Metal device as `Adreno (TM) 830` and
`acceleratorPort=answered 10755`, so a hardware compositor is reachable. What the board does during animation is a
different matter: over a 30.7 s window `R3b DISPLAY submitted=493 shown=484 dropped=0` (about 16 flips per second)
while every one-second `R3b WORK` sample read `submitted=0 completed=0`, and WindowServer was the busiest GUI process
at 21 percent CPU. The governor was not the ceiling; the frame rate is the thing to chase.
