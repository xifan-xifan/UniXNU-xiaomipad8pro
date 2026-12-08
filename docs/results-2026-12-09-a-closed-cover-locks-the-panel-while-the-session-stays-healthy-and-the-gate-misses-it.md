# 2026-12-09 - a closed cover locks the panel while the session stays healthy, and the gate cannot see it

`gop-shot` came back on this boot (first attempt, 155,419 B, `source=flip format=&BGA layout=8-bit`), so the frames that made
tonight's page legs read `UNKNOWN` were not the tool. The shot says what the panel really was:

- the login window, `piano`, `输入密码`, the big clock at 23:22 and again at 23:29;
- `PianoKeyboard: alive at ... hall closed; poll slow` - the cover is physically closed;
- `PianoPolicy: decision: closing the cover: lock (on external power: lock only)` (docs/policy.md section 13:
  `LidCloseOnPower` defaults to `displayOff`, `machdep.piano_policy_lid_sleep_ac` 0, and on AC a close is `Close::lock`).

Behind that panel the Aqua session is fine: `stat -f %Su /dev/console` says `piano`, Finder is running, and
`osascript -e 'tell application "System Events" to get name of first process whose frontmost is true'` answers `Finder`
(`visible of process "loginwindow"` is `false`). So `tooling/native/session-gate.ps1`, which reads the session, passes, and
every leg that reads the panel grades the login window and reports UNKNOWN - which is what `logs/ul188-daily.log` 22:32-22:46
and this 23:20 `-Backdrop` round (`out/shots/ul189-bd-*.png`, all 151-156 kB lock frames) actually did. Until the gate reads
the panel rather than the session, a panel leg's UNKNOWN is only trustworthy beside a shot that shows a desktop.

`private/piano-account-password.txt` holds one candidate and `dscl . -authonly piano <it>` refuses it (checked twice), so the
lock cannot be lifted from the PC side over HID. A `shutdown -r now` (the unattended path, no key press) did run - the console
shows a fresh kernel boot minutes later - but the reboot has not restored reachability: macOS' `en1` carries no address, so
ssh 2222 refuses and the COM6 user pipe answers `no completion marker within the timeout`, which is what
`tooling/native/board-address.ps1` needs to learn the address. The kernel is alive (`PianoDwc3: net: link up, en1 up`,
`PianoA830` lines continuing), so this is a session/network-side gap after a reboot with the cover closed, not a dead board.

Tooling hazard worth remembering: a `win-user-pipe.py --port COM6 --timeout 40` left running holds COM6, and every later
`board-address.ps1` then reports `PermissionError` or no address while the board is answering that very pipe. Kill the stale
python before blaming the board; `board-address.ps1` already writes `.busy` so the resident capture stands down, and only
COM5 belongs to the capture once `-ExcludePorts` is comma-joined (commit 638b80cc).