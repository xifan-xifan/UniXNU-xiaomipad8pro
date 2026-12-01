# 2026-12-01 - the tip kernel dies before the console, and the RAM round that proved it cost the next boot its Wi-Fi

## The RAM round, and what it settled

`fastboot boot out/ram-diag/boot-piano-macos-ram-A-bundled.img` (`79f9315e…`, copied from
`mac-lan:~/Codex/upstream-tip/out/ram-verified-8748-a830-shot/`, sha checked on arrival), driver `logs/ul51-ramdiag.ps1`,
log `logs/ul51-ramdiag.log`:

```
16:40:58 phase A: into ABL over the console          (COM5 "reset fastboot", no key press)
16:41:10 in ABL; console capture on
16:41:20 Sending 'boot.img' (201000 KB) OKAY / Booting OKAY
16:44:40 console now: 4625 bytes                     every line of it is a capture status line, zero console bytes
16:44:40 rebooted from ABL into the installed ESP
```

The board was back in ABL fastboot by about 16:42:05, and the console never produced a byte. Read together with the ESP round
(`logs/ul50c-flash.log`, `logs/ul50-watch.log`), where the entry line certainly carries `piano-usb=2` and the same thing
happened - ABL by ~49 s, no CDC-ACM enumeration, no ssh - the tip-built kernel stops before the USB gadget is up. That rules
out the ul48 failure mode, where XNU and userland came up and WindowServer simply waited forever for a power change: that round
reached the boot guard and printed. This one prints nothing, so it is an early stop, and `boot guard: armed; restart reason
bootloader` in `logs/ul47rb-daily.log` (16:32:42) is the installed system saying its previous restart came from that path.

The RAM image carries `data-persist=2` with a new seed `56780d39`, and its own build log states the collection has the store
guard, so "a store of another seed is kept and Data runs volatile". The last reading before the round is
`seed=b2583ea5 store_seed=b2583ea5 ... errors=0` (`logs/ul47rb3-daily.log`); the reading after it can only be taken once ssh is
back, and until then the store's state is unverified rather than known-good.

## What the RAM round broke

The two boots of the installed ESP that followed it - 16:44:40 (`fastboot reboot`) and 16:50:40 (the kernel monitor's `reset`) -
came up normally in every other respect (console streaming, `PianoPower`/`PianoA830`/`PianoThermal` reporting, panel and DPU
fine), but Wi-Fi never joined:

```
PianoWifi: step 701: waiting for the join profile [+5586 ms]
PianoWifiEthernet: the interface is brought up (enable 1): the stack may send now (the link is down)
PianoDwc3: net: link up, en1 up          (USB side; the host never gets a reachable neighbour)
```

Nothing follows the `step 701` line, so the one-shot `com.unixnu.piano-wifi-join` never handed the profile over, which is what
`logs/usb-console/resident/com-1201-1648.log` shows for both boots. `192.168.31.98` answers nothing that identifies the tablet
and the USB link-local neighbour (`169.254.80.2` on the host's `UniXNU piano network`) is `Unreachable`, so port 2222 is dead.
That also stops `tooling/native/device-switch-round.ps1`, which decides a switch by writing the SDAM boot flag over that ssh, so
an Android round-trip is not available as a recovery either. A warm `reset` over the console was tried and did not help.

Why it broke is not established. The candidates, in the order worth testing: the join one-shot hanging behind airportd
adoption (`docs/drivers/wifi-toggle-rejoin.md`, and `piano-airportd-kick` exists precisely because that adoption is fragile);
the volatile install of a different seed leaving the live layer's join inputs inconsistent; or the radio being left in a state
the next driver start does not recover. A cold boot separates the last one from the other two.

## What is not reachable without the owner

- the kernel monitor is not a shell: its `help` is `log`, `live on|off`, `echo`, `usb`, `usb cold`, `spmi`, `ioreg`;
- `tooling/native/piano-shell.ps1` (the real shell over `/dev/pianousb`) needs `piano-usb-shell=1`, which the daily entry does
  not carry, so nothing can be run on a board that has lost its network;
- every way of picking another ESP entry (`macos-diag`, `fastboot`, `reset`, `shutdown`) and every power cycle needs a key press.

`logs/wifi-watch.ps1` polls `ssh -p 2222 root@192.168.31.98` once a minute for 50 minutes and appends transitions to
`logs/wifi-watch.log`, so a join that arrives late is recorded rather than missed.

Two things follow for the daily set regardless of how this resolves: a RAM diagnostic should be built at `data-persist=0` with
the installed seed, so a diagnostic boot cannot be suspected of touching Data, and the daily entry should carry
`piano-usb-shell=1`, so that losing Wi-Fi does not mean losing the board.
