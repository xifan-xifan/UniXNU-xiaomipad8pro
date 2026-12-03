# 2026-12-04 06:2x: the shutdown-stall report did have samples, our kernel's symbol table is packed, and the sample window opens too early

Corrects a line in `results-2026-12-04-both-witness-channels-close-at-shutdown-start-and-the-park-has-two-routes.md`: of
`logs/shutdown_stall-093836.txt` it recorded "spindump -i / sample -i 全部 No samples，放弃". It is readable and it is full of
samples - 50,234 lines, `kernel_task [0]` with 115 threads. Two things hid that, and both are now fixed.

## Reading it, and the reason `atos` and `nm` lie

The file is a text wrapper: two header lines, then base64 of the spindump binary format. `spindump -i` reads it (it writes
`/tmp/spindump.txt`, not stdout, so a shell read of stdout looks empty). Frames of the kernel then print as
`??? (<538600B5-C291-37B7-A90E-0047A1FFD7A8> + 178060) [0xfffffff00b9ff78c]`, and both `atos` and `nm` resolve those
addresses to data symbols like `_kd_early_buffer+0x...`, because in the kernels this project links the `LC_SYMTAB`
values are packed:

    address = 0xfffffff000000000 + (((nlist.n_value >> 32) & 0xF) << 24) + ((nlist.n_value & 0xFFFFFFFF) >> 8)

Checked against three functions whose identity the stack itself gives away: decoded `_machine_idle` = 0xfffffff00bc4e1b0,
`_assert_wait` = 0xfffffff00ba65580, `_thread_block` = 0xfffffff00ba65e34 - each is at or just above a frame the report puts
in a thread that is obviously sleeping. The kernel's own UUID also identifies the build: 538600B5 is
`out/k273/k27-tree/out/k27/kernel-k273-0075-s0001-native.macho`, so the report belongs to a 0075 boot, not the 0078 boot
that was in the air when it was filed.

`tooling/native/stall-report.py` (new, run it on the Mac) does the wrapper, the `spindump -i`, the decode and the
substitution in one step, and refuses to pretend when the kernel's UUID is not the booted one:

    python3 tooling/native/stall-report.py logs/shutdown_stall-093836.txt <the kernel that boot ran>

For this report: 111 kernel frames, 0 unresolved.

## What the sample actually shows

`Event: shutdown stall`, `Duration: 1.00s`, `Steps: 100 (10ms)`, and the header says the sampling started 2 s after the
stall began; `Time Since Boot: 106s`, `Active cpus: 8`, `Total CPU Time: 0.754s`, of which `kernel_task` is 0.085s.

- All eight `idle #n` threads idle for 0.58-0.98 s of the 1 s.
- The only kernel threads using CPU are ours: thread 0x11d 0.042 s inside PianoTouch (its poll loop, 97 samples in
  `PianoTouch+43540 -> _thread_block_reason`, 2 in `_delay_for_interval`) and thread 0x113 0.027 s inside PianoKeyboard
  (93 samples in `PianoKeyboard+47464 -> _delay_for_interval`). Both are their normal paced loops, still running during
  the shutdown.
- `IOServiceTerminateThread` (0x6f) is asleep, all 100 samples: `_Call_continuation -> IOService::terminateThread ->
  _lck_mtx_sleep -> _thread_block_reason`. That is the IOKit terminate worker between batches, not a driver's `stop()`.
- Every IOKit work-loop thread, `IOPMrootDomain` included, sits at `IOWorkLoop::threadMain+0x0`.
- `NativeUfs` and `IOStorageFamily` frames appear only under spindump's own `com.apple.spindump.stackshot_parsing`
  queue and under `apfs_purgatory_cleaner` (last ran 5.3 s ago) - i.e. the storage stack was doing ordinary background
  work, not being waited on.
- launchd: main thread in `__sleep_continue`, and a dispatch queue literally named
  `com.apple.xpc.launchd.shutdownstall` / "executing shutdown stall task" - that thread is the one writing this report.

So the thing being corrected is not just the "No samples" line: the earlier "the stall has no uninterruptible wait in it"
was read from a window that opened 2 s in and lasted 1 s, and this sample shows a kernel that is simply idle at that
moment. Where the restart sits for the next several minutes is outside the window, and no fix can be argued from its
silence.

## What follows for the next kernel candidate

Two changes, and the second is what this file argues for:

1. the `piano-halt: begin <name>` markers at the calls no stage brackets (246, 275, 281, 289, 313, 355 in
   `bsd/kern/kern_shutdown.c`), as the previous file's table left it;
2. at the 0079 deadline, print a backtrace rather than only a stage name - and let
   `piano-restart-failover=panic` make the deadline panic instead of calling `piano_psci_reset()`, because the panic
   path prints every thread's backtrace symbolically on the console, and the console ring is retained
   (`pstore-console=0x9cb00000`, `pstore-console-size=0x700000`) and readable after the fact with
   `tooling/native/console-witness.ps1`. A diagnostic boot argument, so the install set keeps the reset behaviour.

Built, to be run: `tooling/native/stall-report.py` was run against `logs/shutdown_stall-093836.txt` and the 0075 kernel,
and its output is the source of every stack quoted here; nothing here was read from the tablet.
