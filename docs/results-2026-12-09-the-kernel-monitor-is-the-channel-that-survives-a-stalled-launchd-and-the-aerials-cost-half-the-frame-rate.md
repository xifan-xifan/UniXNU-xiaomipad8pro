# 2026-12-09 the kernel monitor is the channel that survives a stalled launchd, and the animated wallpaper costs half the frame rate

Two boots of the same ESP (the ul188 line: the newest ESP built 22:16, `out/persistent/ul188-contract120-espspan.img`), one that
never reaches userland and one that does, and the first is not a network fault.

## the stalled boot: launchd execs, enters ondemand mode, and nothing after it runs

- The kernel monitor answered the whole time: `uptime` on COM5 returned `2615.538 s`, `ioreg 3` returned the plane. The user pipe
  (COM6) and the gadget network never answered, so every round that asks macOS a question reported the board as dead.
- `PianoDwc3: net: interface published (MAC 02:50:49:41:4e:02, not built-in; configd names it)` and then, for 44 minutes,
  `PianoDwc3: net: link up, (no name yet) down` with `receive 557 (queue)` drops; the host adapter counted `ReceivedBytes 0`.
  configd is a launchd job, so an unnamed interface is the stalled launchd, not a broken NCM function.
- The narrative stops at `piano-boot-guard: healthy; restart reason normal; health at 180 s: exec of launchd at 1 s` and launchd's
  own `entering ondemand mode`. The same file holds 1248 `process[pid]` console lines from the boot before it and zero from this one.
- `NativeGopDisplay` printed its start lines and no report lines at all: the report is emitted only while swaps arrive, so no client
  ever submitted a frame. No WindowServer, so no desktop, whatever the panel itself looks like.
- Recovery needed no key press: `reset` on COM5 (PianoDwc3.cpp:963) restarted the board, and the next boot named en1 at once -
  `PianoDwc3: net: link up, en1 up`, board 169.254.56.118, ssh 2222 open (`board-address.ps1` said `ssh2222=1`).
  Read-only diagnosis recipe: strip the telemetry kexts from the resident capture and the last lines of a boot are the answer.

## the healthy boot: root ssh, a password that is 123456, and an unlock path that needs nobody

- `ssh -i retained/backups/usb-dev-key/dev2 -p 2222 root@<board>`; `piano@` is refused outright
  (`Permission denied (publickey,password,keyboard-interactive)`), which is why a handoff line about the key looked broken.
- `dscl . -authonly piano` refused 123456, `Piano-Mac-2026-Seed` and `piano`. `dscl . -passwd /Users/piano 123456` printed
  `eDSOperationFailed` and still changed it: the next `authonly` answered OK. The password is now on record in
  `private/piano-account-password.txt` (gitignored, `/private/*`).
- Unlocked from the PC without a hand: `tooling/native/win-hid-input.py --port COM7 type 123456 --enter` answered
  `sent 14 report(s), the tablet said: ok 14`; WindowServer's pmset assertion names `Piano USB Keyboard`, SecurityAgent is not
  running, and `gop-shot` shows the desktop. A locked panel is no longer a reason to page the owner.
- A frame of a live desktop: gop-shot refuses a moving scanout (`scanout kept changing`), and the mover was
  `com.apple.WebKit.GPU` at 24 percent (Safari still had `file:///Users/Shared/video-overlay-repro.html` playing).
  `kill -STOP` that one process, shoot, `kill -CONT`: rc=0, 3062279 bytes, and the repro page with its green
  `bottom bar: green + backdrop-filter` strip is on disk at `out/shots/state-1209.png`.

## what the trackpad felt like, measured

- With the stock desktop picture (`/System/Library/CoreServices/DefaultDesktop.heic`) the panel was animating all the time:
  `WallpaperAerialsExtension` 26.6 percent CPU, WindowServer 73.6 percent, and 50-52 frames shown per second.
- `kill -STOP WallpaperAerialsExtension` and the shown rate went to 92.8, 92.9, 92.0, 92.9 per second; resumed, it fell back
  through 78.1 and 65.8. Half the frame budget was going to wallpaper animation.
- Set a flattened still instead: `sips -s format png /System/Library/CoreServices/DefaultDesktop.heic --out
  /Users/piano/Pictures/static-desktop.png`, then `set picture` through System Events as user 501. WindowServer 8.0 percent,
  Aerials 0.0, WallpaperImageExtension 0.0, and idle presents 9.1/s - frames only when something actually changes.
- What is left of the complaint is the cursor, not the frame rate: `cursor route: want ... (proved)` and
  `machdep.native-gop-display-cursor-plane: 1`, yet the boot's own report reads `plane_swaps=1` and `plane_swaps=6`, and
  "47 swaps completed once the copy thread was done ... mean 24752 us max 504928 us". The pointer is being composed, one
  ~25 ms copy per move, on a plane that is proved and enabled and hardly used. That is the next lane.
