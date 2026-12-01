# 2026-12-01 - the kernel rebuilt at the tip reset into ABL fastboot fifty seconds in, and the ESP before it did not

## What was being chased

`ul47-backlight.img` is the set every acceptance leg has been passing on, but its kernel is not reproducible from git: it was
built in `mac-lan:~/Codex/upstream-tip` at `2b2f6753` with the PianoBacklight stay-lit change sitting in the working tree. The
fix was to rebuild the same collection from committed history so the installed kernel is named by a commit (`ul50-displayhold.img`,
`f12ae28c5d85351b4c6cb31491543b25115c2e810c8a3745c1abadb47cb3a94a`, built at `39edb0c4`, kernel `20fc1d04865a071281809c5df45cbda6c003df6c4a24f31febdfd11f1a24aa12`).
It was written to the ESP at 16:06 and did not come back.

## What the board did

Two `fastboot reboot` rounds, both the same (`logs/ul50c-flash.log`, `logs/ul50-watch.log`, `logs/usb-console/ul50c-first-com.log`):

- 16:06:19 and 16:18:01: reboot into the new ESP; ABL fastboot is back at 16:18:50 (49 s), and never left again;
- `slot-retry-count:a` stays 5 and `slot-successful:a` stays `yes` across both rounds, so ABL never saw a failed boot - the same
  signature ul48 had (`docs/results-2026-12-01-the-backlight-hold-left-a-lit-lamp-over-a-dark-panel.md`): XNU starts and the
  Gunyah watchdog or the boot guard resets it before userland reports ready;
- `ssh root@192.168.31.98 -p 2222` never answered, and no CDC-ACM console enumerated on the host during either window.

The control was run nine minutes later on the same board and the same cable: the ESP written back to
`ul47-backlight.img` (`42f09c84…`) booted to `kern.boottime` 1796113790 at 27 s (`logs/ul47rb-flash.log`), with the DPU snapshot
reading `mode: live 120 Hz`. So the board, ABL, the ESP partition and the Data store are all fine, and the only changed input is
the kernel image.

## What actually differs between the two collections

Compared from the build records rather than assumed:

| item | ul47 | ul50 | same? |
| --- | --- | --- | --- |
| `EFI/UniXNU/Payloads/kernel.macho` | `5edaaa9f…` | `20fc1d04…` | **no** |
| `EFI/UniXNU/Payloads/kernel.macho.adt` | `a19bc8d6…` | `41605939…` | no (follows the kernel: the boot-args tail is an ADT property) |
| `EFI/UniXNU/unixnu.toml` | `b6258d1a…` | `188c1e17…` | no (follows the kernel: the split point moved) |
| `EFI/UniXNU/Payloads/scratch-data.img` (the userland seed) | `a1d64f60…` | `a1d64f60…` | yes |
| `EFI/UniXNU/Payloads/kernel.macho.trustcache` | `12c24bc4…` | `12c24bc4…` | yes |
| staged firmware (`fs19xx.fsm`, `vpu35_4v.mbn`) | present | present | yes |
| Data store | seed `b2583ea5…`, `linux_data` LBA 117735999 | identical, and the maintenance session re-read it as `IS the one this ESP resumes` | yes |

The boot arguments were the first suspect and are innocent. `line_bytes` reads 725 on ul47 and 700 on ul50, which looks like a
dropped knob, but that is only where `build-k273-esp.py` split the line: `native-gop-display-120=1` moved from the fixed entry
line into the ADT tail (`piano-boot-args-macos`). Concatenating each record's entry line with its own `boot_args_split.tail`
gives 75 tokens and 1538 bytes on both sides, with an empty difference in both directions - `piano-backlight=3`,
`piano-touch-flip=2` and every `configs/daily-boot-args.json` requirement are in both.

So the kernel image is the only variable. Narrowing it further on the host: `git diff --stat 2b2f6753..39edb0c4 -- package/` is
253 commits wide and touches only `package/PianoBacklight` (`Ktz8866.h`, `PianoBacklight.cpp`, its host test), and that change
only sets `displayOn_` inside the lamp controller's `setDisplay()` - it cannot hold a DPU power change or WindowServer's
completion, which is what ul48 died of. The remaining candidates are therefore below the kexts: the k27 0075 kernel collection
that `upstream-tip` relinks now, and the patches that go into it.

## Not done, and what it would take

- The installed kernel is still `5edaaa9f…` (ul47), and its provenance is still `2b2f6753` plus an uncommitted patch. The
  acceptance legs stay valid for the bytes that are installed, not for a commit.
- The next cut is a console, not another ESP write: `fastboot boot` the RAM image the same build produced, at
  `mac-lan:~/Codex/upstream-tip/out/ram-verified-8748-a830-shot/boot-piano-macos-ram-A-bundled.img` (`79f9315e…`), and read it
  through `tooling/native/run-console-ram-k273.ps1`. That record carries `data-persist=2`, so a RAM round with it does write to Data:
  rebuild it at `data-persist=0` first. The boot after that writes nothing to the store, and its last lines before the reset say which
  side stalled; without that line this stays an unattributed early reset.
- Two host-side facts worth having before another tip round: which kernel collection (`kernel-k273-00NN-…`) went into ul47, and
  whether `build-k273-esp.py` was ever asked to rebuild it (its own refusal text says "rebuild the kernel collection with k27
  0076" when the argument line no longer fits, and ul50's log shows `kernel-k273-0075-s0001-native.macho`).
