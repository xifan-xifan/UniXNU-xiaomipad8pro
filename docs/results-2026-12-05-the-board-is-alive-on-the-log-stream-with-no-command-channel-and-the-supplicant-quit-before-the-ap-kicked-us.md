# The board is alive on the log stream with no command channel, and the supplicant quit before the access point kicked us

The question this answers is the operators: why does every round end with a request to press a key.

## The board is running macOS and talking

`logs/usb-console/ul123-boot.log` (capture started 13:32:06) streams PianoA830 and PianoPower telemetry with advancing
timestamps: `R3a ACK at-us=4242097662` at the first read and `R3a TEMP at-us=4389468822` about 146 s later, which is wall
clock. So this is not a parked or powered-off board. The same lines carry the two known defects of this boot:
`R3a TEMP ... rounds=6 period=5000 age-ms=4363438` (the thermal feed stopped 26 s into the boot) and
`R3b LV ... lvl=1 mhz=160 cap=1 cause=hard` (the Adreno is pinned at the floor, which is what the operator feels as lag).

## No channel takes a command

| channel | result |
| --- | --- |
| ssh 192.168.31.98:2222, ping | `Connection timed out`, `Request timed out` |
| USB network 169.254.80.2 | `Request timed out` |
| adb, fastboot, `Get-PnpDevice` | empty list, no arrival in nine hours |
| COM5 | log stream only; `help` from the monitor is unanswered |
| COM6 (the user pipe, `pianousb-shell`) | opens, answers nothing to `help` |
| COM7 | `err verb` (the HID injection parser) |

The 04:14 unattended door (boot flag once-android -> HyperOS -> `adb reboot bootloader`) never reached its second step: the
restart was asked of a macOS whose userspace had already gone away, and after it no USB function face appeared at all.

## Why ssh died: the supplicant exits and launchd leaves it stopped

The archived serial evidence for the Wi-Fi failure is `EAPOL (to the port 0, no client 44)` followed by
`deauthentication, reason 15` on every association. Reason 15 is a four-way-handshake timeout, and `port 0, no client` is the
driver saying nobody is listening on the 802.1X port - because the supplicant had already exited:

- `piano-wifi-supplicant.c` treated a closed port as the end of the program (`the port closed`, then `break`, `return 0`);
- the job's `KeepAlive` was `SuccessfulExit = false`, so a clean exit is exactly the case launchd will not restart.

One 802.1X-port teardown - a driver recovery, a Wi-Fi toggle, the kext reloading - therefore costs the rest of the boot its
network, and with it ssh, and with it every door that needs ssh.

## What changed

`tooling/native/piano-wifi-supplicant/piano-wifi-supplicant.c`: the old body is now `session(..., int *finish)`, and `run()`
reopens a session whenever one ends for a reason other than `--once` (a closed port says
`the 802.1X port closed (No such device): reopening`). `tooling/native/piano-wifi-supplicant/com.unixnu.piano-wifi-supplicant.plist`:
`KeepAlive` is plain `true`, so a crash is restarted too.

Verified on the build host (`mac-lan:~/Codex/upstream-tip`): compiles with the host suite's flags
(`-Wall -Wextra -Werror -fsanitize=address,undefined -fno-sanitize-recover=all`), `--self-test` reports `PASS: 0 failure(s)`,
`plutil -lint` OK, and `tooling/userland/test-stage.py` reports `PASS: 0 failure(s)` with the new job file staged.
**Built, to be run:** the reopening has not been seen on the tablet, because there is no channel through which to install it.

## The doors, and which one needs a hand

1. The ESP set is only writable from ABL fastboot, and nothing reachable from a running macOS can get there: the console
   `reset fastboot` loses the restart reason, the monitor that could restart the board does not answer, and the boot flag byte
   only selects Android or macOS (`firmware/selector/bootflag.h`, requests 1-6).
2. The door that does not need a hand (boot flag once-android -> HyperOS -> `adb reboot bootloader` -> write the ESP,
   `tooling/native/android-door-chain.ps1`) needs ssh for its first step. It becomes usable the moment the supplicant fix is on
   the board and stays usable, which is why this fix is worth a flash on its own.
3. Userland-only changes do not need an ESP write at all once ssh is back: `stage.py --live` plus `apply-update.sh`
   (docs/userland.md 7.2-7.4). Open question to settle on the first ssh session: whether a re-signed Mach-O with a new CDHash
   is refused by the installed trust cache, which decides whether the supplicant itself rides a live layer or only the next ESP set.
4. The backup door worth building next: give the boot flag byte a one-shot "this boot goes to fastboot", so the selector takes
   the ABL path it already implements for the volume-down key (`selector.c: restart_bootloader`) after a plain reboot. That door
   depends on neither ssh nor the kernel restart path.

Until one of those is in place, the only way to put a new boot set on the board is the operator holding power and volume-down.
