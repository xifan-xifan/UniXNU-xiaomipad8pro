# 2026-12-10 - the 27.3 network headers came from the family repo, and a second copy in inc-hid won the include order

The clean train kernel (kbuild-0153, `1ceae75ff82ca0739f345ffccaba857ac334ec331a82052c0d937160cad31dad`) linked ten of the eleven
native kexts and then refused `PianoNullEthernet`: `unresolved symbol __ZN19IONetworkController29_RESERVEDIONetworkController5Ev`.
The link is twenty minutes long, so the symbol was twenty minutes late; both sides of it are readable in seconds, and the base
collection's own vtable says what its padding is:

    $ python3 tooling/kc/kc_vtable.py out/inputs/k273/kc/kc273-mac17j.bin IONetworkController

`IONetworkController` answers slots 2 to 5 with real methods (`outputStart` through `networkInterfaceNotification`) and pads 8 to
31, which is what IONetworkingFamily 188 declares: 0 and 1 used, 2 to 5 used under `#ifdef __PRIVATE_SPI__` and padding in the
`#else`, 6 and 7 used, 8 to 31 padding. The staged set was the 27.2 SDK's `Kernel.framework` copy, which has no `__PRIVATE_SPI__`
branch at all, so it reserved 2 to 5 - and a kext compiled against it puts `_RESERVEDIONetworkController2..5` in its derived
vtable, thunks this base does not have.

Neither the Kernel.framework in the 27.2 SDK nor the 27.3 KDK can answer: the SDK copy is the older public one, byte-identical to
`kh-full`, and the 27.3 KDK carries kernel (`osfmk`, `kern`) headers only, with no `IOKit` tree at all (`find` for
`Kernel.framework*/Headers/IOKit` under `~/Codex/kbuild-0153/kdk-notb` is empty). The family's own OSS repo has it:
`apple-oss-distributions/IONetworkingFamily`, tag 188 - the four `IOKitUser` queue headers that the family repo does not carry
(`IOBasicOutputQueue.h`, `IOGatedOutputQueue.h`, `IOMbufMemoryCursor.h`, `IOPacketQueue.h`) came from the previous set, so
`inc-net-piano` is 18 files and self-contained.

Reading that header needed a checker fix, not a define. `OSMetaClassDeclareReservedUsed(IONetworkController, 2)` and
`OSMetaClassDeclareReservedUnused(IONetworkController, 2)` both appear in the file, either side of `#else`, and these kexts compile
the private branch (`PianoNullEthernet.cpp` and `PianoUsbNet.cpp` `#define __PRIVATE_SPI__` themselves, so a `-D` on the command
line is a `-Wmacro-redefined` error). `check-vtable-padding.py` counted the `Unused` lines only and called the current header
stale; it now cancels, within one file, a slot that the same file declares used.

Per file is the load-bearing part of that rule. Cancelling used slots across the whole header root hid the next finding: the
staged `inc-hid` set is a full `Kernel.framework/IOKit` copy and therefore carries its own `IOKit/network/`, still 27.2, and
`build-native-piano-dwc3.sh` puts `-I inc-hid` before `-I inc-net-piano`. `PianoNullEthernet.o` and `PianoWifiEthernet.o` came out
at 8 to 31 while the freshly compiled `PianoUsbNet.o` still referenced `_RESERVEDIONetworkController2..5`, which would have stopped
the collection link exactly where the last one stopped. Two headers of the same family disagree and the include order decides,
silently and per translation unit. `inc-hid/IOKit/network/` is now the same 188 files (the 27.2 copies are in
`~/Codex/kext-headers-bak/inc-hid-network-27.2sdk`), and the checker reads only the four sets that
`tooling/kernel/build-kernel.py` hashes, so a stale tree parked under the header root - an old `out/x12377` staging copy was -
cannot answer for the headers the compile uses.

    $ python3 tooling/kc/check-vtable-padding.py --kc out/inputs/k273/kc/kc273-mac17j.bin --headers ~/Codex/kext-headers
    ...
    11 base classes match kc273-mac17j.bin

Header set digest with both fixes: `53c186127243dbf068146b23eba73d8dbc313b125045a477c4336e41e9a1b2b7` (`K27_KEXT_HEADERS_SHA256`
for `~/Codex/kbuild-0153-kexts.sh`; the set before this change was `0cda14be3028af228ddce6726288ea18cb8131895d9f6732e5db825dfb91d708`
with `inc-net-piano` alone, and `bc927c20...` with the 27.2 SDK copies in both places). Padding moves what a derived class
inherits, so every native kext object is rebuilt against it rather than relinked.

Host side only: nothing was written to the tablet, and `PianoUsbNet.o`'s low padding thunks are the reason that was correct.
