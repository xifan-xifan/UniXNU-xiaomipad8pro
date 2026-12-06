# 2026-12-06 - a restart on ul137 panics on its own failover thread, and the host cannot reach the board afterwards

Unit `7ccdd855`, installed `ul137-switcher` (`ffa1f769da624d8b...`, kernel 0087). The acceptance chain's
`normal-restart` leg asked for one restart at 14:20:32 over ssh. The whole exchange, from the resident capture
(`logs/usb-console/resident/com-1206-1410.log`, line numbers as they stand):

```
25526 shutdown DOMAIN_DEACTIVATE -> WRITE_DISABLED
25528 shutdown WRITE_DISABLED -> WAITING_ON_COALITIONS
25715 shutdown LAUNCH_SHUTDOWN_TEARDOWN -> WAITING_ON_QUIESCE
25716 launchd quiesce complete
25717 reboot: pid 1 launchd opt 0 error 0
25718 piano-restart: reboot_kernel entered, howto 0
25719 Attempt to take mutex 0xfffffff4eda18798 with preemption disabled (1) @lock_mtx.c:184MACH Reboot
25720 piano-boot-guard: a restart began at 129162 ms (PEHaltRestart): the health decision will leave the restart reason alone
25721 Nested panic string:    (four of these, all empty)
```

The kernel then stayed alive on its own: the kext timers printed every five seconds up to `[1470s]` (14:43, twenty-three
minutes later), `PianoWifiEthernet` reported `en0 ... up 1, running 1` and ICMP answered, but port 2222 refused every
connection, the USB user pipe on COM6 opened and answered nothing, `fastboot devices` stayed empty, and the two console
`reset` asks the mailbox typed (`sent 6 B to COM5: reset` at 14:39:55 and 14:41:06) got no reply. Nothing on the host can
end this state; the physical long-press is the only door, which is the fact the owner is tired of being asked to use.

What panics is our own backstop. `piano_restart_failover_arm` (0079, with 0082 and 0084 on top) claims the restart clock
under `piano_failover_lock` - a simple lock, so preemption is disabled - and calls `kernel_thread_start` **inside** that
lock. Starting a kernel thread allocates, and an allocation takes a mutex: that is exactly the `lock_mtx.c:184` panic,
four instructions after `reboot_kernel` printed its line, with nothing between them in the source. The zone's fast path
usually needs no mutex, which is why some restarts on this set finish and some do not, and it means every "restart worked"
seen since 0087 went in has to be read as *the panic fired and 0087's panic-reset took the reset*, not as a clean restart.

Why no backstop reached it: 0082 hands the watchdog over **after** the thread starts, so the panic precedes the hold; the
boot guard is still the watchdog's holder at that point and keeps petting every ten seconds (`holders guard; 18 pings,
longest gap 10.0 s` at the 180 s health decision), so the 32 s bite is never armed for this restart. 0087's panic-reset
needs `piano_restart_started`, and that mark is taken on the platform entry - the guard's line at 25720 is the panic's
own halt path, one print after the panic, so 0087 had nothing to act on. Both are ordering problems in the same function.

Fix: k27 0088 (repo `a150c7f1`, `patches/k27/0088-k27-piano-restart-failover-the-failover-thread-starts-after-the-clock-s-lock.patch`)
claims the clock under the lock, unlocks, and only then starts the thread; the `no thread` branch still gives the clock
back. Built on the Mac (`mac-lan:~/Codex/upstream-tip/logs/kernel-0088.log`, exit 0):
`kernel-k273-0088-s0001-native.macho` is `9b6e6f87eecd1cce...` against 0087's `1c8806dbf3d0276e...`, and the patch
round-trips (`git apply --reverse --check`, `--check`, `apply` all clean). **Built, to be run**: the tablet has not seen it.

Still open, recorded rather than fixed: the mark-vs-panic window above (moving the mark earlier would also move 0078's
decision to carry the restart reason to normal, which is the switcher's contract), and the watchdog bite, which this unit
has still never been measured taking.
