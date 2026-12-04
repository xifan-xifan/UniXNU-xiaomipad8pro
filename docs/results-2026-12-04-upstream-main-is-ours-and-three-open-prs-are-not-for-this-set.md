# Upstream main is already ours, and its three open PRs are not for the set under acceptance (2026-12-04)

The owner asked again what upstream has new. Fetched at 15:36: `upstream/main` is `5ba8df86d8` ("README: add Xiaohongshu follow QR
code"), which is an ancestor of this tree - `git rev-list --count HEAD..upstream/main` is 0 - so there is nothing to merge from
main. `git ls-remote` shows nine refs; besides HEAD and main there are PR heads 2-5 (all merged or abandoned, none carrying
commits this tree lacks) and three open ones, each exactly one commit ahead of us:

| PR | Head | Author, date | What it is |
| --- | --- | --- | --- |
| 10 | `bab82394b9` | mccding, 2026-12-02 21:55 | `package/SoftwareAES`: FairPlay `0x899` key, a telemetry sysctl, an opt-in `PianoFairPlayStack` kext set, plus `build-native-image.sh` and `test-native-image.py` changes |
| 11 | `d68159b7ad` | mccding, 2026-12-02 21:59 | `package/AppleKeyStoreState`: a pinned software `AppleKeyStore` packaged as an opt-in kext (`NativeKeyStoreEvents`, `PianoKeyStoreBridge`, a closed-boundary host test), one line added to `configs/k27-native-kexts.txt` |
| 12 | `f374ea3fbd` | mccding, 2026-12-02 22:13 | `k27`: comma-separated `NativeSandboxGrantProcess` lists, as `patches/k27/0078-k27-native-sandbox-grant-list.patch` with a host test |

None of the three touches the display, the compositor, the audio path or the touch driver, so none of them is a candidate fix for
what the owner reported today (the fullscreen animation, the mute after a few transitions, the controls that stay invisible until
hovered). PR 10 and 11 are DRM-adjacent capability work - FairPlay playback and a software AppleKeyStore - and PR 12 is the wifi
menu's sandbox grant.

PR 12 is the one with a real conflict: it adds `patches/k27/0078-k27-native-sandbox-grant-list.patch`, and our slot 0078 is
already `0078-k27-piano-restart-word-a-restart-asked-for-takes-the-restart-reason-with-it.patch`, with our series running through
0082. Our own kernel hook also has different semantics, and that is recorded rather than discovered today
(`docs/drivers/wifi-menu.md:665`: our hook compares the whole property with one process name, so a comma list would never match
here). Adopting it means a new kernel patch, which means a new kernel hash.

## Decision, and when to revisit

Not now. The set under acceptance is `ul105-restartwdt.img` (`1536c2cce9ba4d98...`) with the diagnostic twin
`ul106-touchinject.img` (`4024e9077b92ae94...`), and the whole point of locking them is that a kernel, an ADT or a kext set does
not move underneath an acceptance pass. Three upstream PRs that upstream itself has not merged yet, one of which replaces a kernel
patch slot, are exactly the kind of mid-debug version drift the owner asked not to be mixed in.

Revisit after the acceptance record for the locked set is in: PR 12 needs a slot of its own (0083 or later) plus a decision on
whether the wifi menu ever needs a second granted process, and PR 10 and 11 are opt-in stacks worth evaluating once the question on
the table is DRM playback or keystore rather than the panel and the amps.
