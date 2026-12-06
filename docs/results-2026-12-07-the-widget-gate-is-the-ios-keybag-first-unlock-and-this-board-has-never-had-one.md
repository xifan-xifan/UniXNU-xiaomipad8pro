# The widget gate is the iOS keybag first unlock, and this board has never had one

Measured 2026-12-07, following
`docs/results-2026-12-07-the-three-desktop-plates-are-blocked-in-chronod-before-the-provider-is-ever-asked.md`.
Board `ssh -p 2222 root@192.168.31.98`, control `ssh mac-lan` (MacBook Pro, macOS 27.2.1). Both sides were asked the
same way: restart chronod (`pkill -x chronod`) and read its own first minute of logging.

## The divergence

| chronod category | board | stock Mac |
| --- | --- | --- |
| `keybag` | `Has unlocked since boot: false` | `Has unlocked since boot: true` |
| `keybag` | `Transition: disabled -> unknown` | `Transition: disabled -> inGracePeriod` |
| `timeline.store` | `Data protection level changed to ClassD available` | `Data protection level changed to ClassA available` |

That is the cause of the blocked entries in the earlier file. ChronoKit asks the iOS keybag whether it has unlocked this
boot, keeps any entry whose widget asks for data protection in `blocked` while the answer is no, and rejects the
`.initial` reload before the provider is contacted - which is exactly the `BLOCKED 3 / REJECT 3 / TS_OK 0` the gate tool
reads on this board and never on the Mac.

## What is not the difference

Inventory. The stock Mac carries the same stack: `/usr/libexec/keybagd` (same 583280 bytes),
`MobileKeyBag.framework`, `/System/Library/LaunchDaemons/com.apple.mobile.keybagd.plist`, `/var/db/keybags/persona.kb`,
`/private/var/db/CVMS`. The board runs keybagd (pid 113) and securityd; nothing is missing and nothing is disabled. It
is state, not parts.

Posting the notification chronod listens for does not open the gate: `notifyutil -p kMobileKeyBagFirstUnlockNotificationID`
on the board produced no chronod keybag transition and no timeline reload, because chronod re-queries the keybag instead
of trusting the post. `notifyutil -g` reports 0 for that token on both machines, so the token itself is not a usable
signal either way.

One measured difference in state: `/var/db/keybags/persona.kb`. The Mac holds two personas, one of them the reserved
system persona UUID `FFFFEEEE-DDDD-CCCC-BBBB-AAAA000000F8` alongside a normal one; the board holds a single persona
`10D72B31-65C6-4ED0-90FE-5BC7F68F60CE` and no reserved system persona. That is consistent with class A never being
unlocked here, but the claim is not yet proven - the persona blobs were not decoded on either side.

## Reading of it

`keybagd` in this image is the iOS daemon, and its state fields are all Secure Enclave shaped
(`keybag_state_se_*`, `aks_get_*`, `AKSIdentity*`). This SoC has no Apple Secure Enclave, so the inference is that the
first-unlock path can never complete here. That is an inference, not a measurement: the measurements above are the
keybag answers and the persona list. The measurement that would settle it is decoding both `persona.kb` blobs and
reading keybagd's own AKS calls in the boot window.

## Consequence and unblock

Nothing in the widget path is ours to fix by configuration. The row stays open, and the visible cost is the three stock
plates (`CalendarMonthWidget`, `weather`, `PhotosReliveWidget`) that show ChronoCore placeholder art forever, because
chronod will not ask their providers. Opening the gate needs one of: a keybag that reports an unlocked class on this
platform, or a ChronoKit-side data-protection provider that answers like a stock Mac (`ClassA`, `inGracePeriod`). Both
are image changes, not launchd knobs, and neither is on the daily-use critical path the way the browser controls are.

`tooling/native/widget-gate-check.ps1` now prints the keybag triple as `KB1`/`KB2`/`KB3`, so the gate and its cause are
both numbers, with `-Mac` for the control (`sudo log show`, and `sudo pkill -x chronod` before it to get a fresh add).
