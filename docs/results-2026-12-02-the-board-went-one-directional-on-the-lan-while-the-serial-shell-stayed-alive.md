# 2026-12-02 - the board went one-directional on the LAN while the serial root shell stayed alive

Round `ul47i`, leg `sw2-macos`: the flash and the reboot were normal (`slot a: successful=yes`, image
`boot-piano-macos-persistent-v6-sealed.img` sha256 `df6d5a18...`), and the console says macOS came up about 3 m 42 s after
the reboot - `PianoThermal: [570s]` at 02:36:34, WindowServer, Dock and MenuBarAgent all holding GPU mappings, so the desktop
was running. What did not work was reaching it.

## What the board said about itself (read through the USB serial root shell, nothing written to disk)

    en0: ... inet 192.168.31.98 netmask 0xffffff00          (the address the round was looking for)
    netstat -an -p tcp | grep 2222 ->  tcp4  *.2222 LISTEN   (sshd up, both families)
    ping -c 2 192.168.31.1  ->  2 packets received, 0.0% loss, avg 6.9 ms
    arp -a -n -> ? (192.168.31.57) at 88:f4:da:5f:67:98 on en0   (the PC, resolved)
    ping -c 3 192.168.31.57 ->  3 packets transmitted, 0 packets received, 100.0% packet loss

## What the PC said

    Get-NetNeighbor 192.168.31.98 -> 00-00-00-00-00-00 Incomplete   (repeatedly, across ten minutes)
    ping -n 20 192.168.31.98 -> 20 sent, 0 received
    ssh -p 2222 root@192.168.31.98 -> connect: Connection timed out
    find-tablet.py --subnet 192.168.31 --port 2222 -> nothing on the whole /24, several times

So: the board had the right address, a listening sshd, a working path to the router, and the PC's MAC in its ARP table, and
still no frame the PC initiated ever arrived. The board's own frames left fine - the access point acknowledged 2876 of 2904
(`PianoWifi: level 8 while associated: sent 2904 frames ... acked 2876`), and its side of that count is mostly the ARP
requests it kept re-sending for an address it never got an answer about.

## Things that were tried on the running board, in order, none of which wrote to disk

1. `ifconfig en0 down; sleep 3; ifconfig en0 up` - the association came back with the same lease; the PC still could not
   resolve it, and one later burst got 2 of 3 ICMP replies before going back to silence.
2. `caffeinate -dis` in the background - `pmset -g` then read `sleep 0 (sleep prevented by caffeinate)`,
   `displaysleep 0 (display sleep prevented by caffeinate)`, so the machine was not in any sleep state while unreachable.
3. A 1 Hz ping to the PC, then a 5 Hz `ping -i 0.2` to the router, to hold the radio awake from the board's side. The PC's
   15-ping burst during the 5 Hz flood got 1 reply; before it, 0 of 20.

None of them restored the path, so the leg was left to fail on its own deadline rather than reflashing anything.

## Why this is not a build difference

The same installed set answered the same round 6 minutes earlier: `sw1-macos` flashed at 02:16:57 and had a root shell at
02:22:02. Nothing was written between the two legs except the Android boot in between. The reachable state is one a boot
settles out of, roughly ten minutes in, and the unreachable state is where it stays.

## What is still open

Which side drops the inbound frame is not settled. Two candidates, in the order they should be tested: the RX path in
`PianoWifi` when the interface has been idle - the counters above show delivered-to-`en0` traffic and no drops of our own, so
the interesting question is whether it wakes for a DTIM-carried frame at all - and the access point, which may have stopped
bridging this client to its peers. A BSSID read from the board against the PC's own, plus `PianoWifi` RX counters while the
PC floods ARP at it, separate them; neither was available at 02:40.

## What the tooling does now

`tooling/native/wifi-verify.ps1` (commit 65df4c7f) spends the polling window reading `ifconfig en0 | grep "inet "` and
`uptime` through [piano-shell.ps1](../tooling/native/piano-shell.ps1), then allows exactly one interface bounce and one normal
reboot before it gives up, and says in the leg log which of those it tried. The user pipe is the reason this was diagnosable
at all at 02:40 with nobody in front of the tablet: it answers `root@Xiaomi-Pad-8-Pro` on COM6 while the network is dead.

## 02:52 - the frames do arrive

`tcpdump -en -i en0 -c 40 arp or icmp` on the board, started from the serial shell while the PC pinged 25 times:

    10:52:28.624944 02:50:49:41:4e:01 > 88:f4:da:5f:67:98, ethertype IPv4 (0x0800), length 98:
        192.168.31.98 > 192.168.31.57: ICMP echo request, id 59167, seq 0, length 64
    10:52:30.002754 88:f4:da:5f:67:98 > ff:ff:ff:ff:ff:ff, ethertype ARP (0x0806), length 42:
        Request who-has 192.168.31.98 tell 192.168.31.57, length 28

40 of the 45 lines mention the PC's MAC, and the PC's ARP broadcasts are among them. The capture filter saw the requests, the
PC never got an answer (`arp -a` stayed `Incomplete`), and no `Reply 192.168.31.98 is at 02:50:49:41:4e:01` line appeared at
all, so the frame reaches the interface and nothing answers it. That moves the question off the access point and onto why the
ARP request is not answered: either the delivery stops at the capture tap and never reaches the protocol stack, or it reaches
the stack and `arp_input` decides not to reply. The two are separated by clearing the ARP cache (`arp -d -a`), leaving the PC
to keep asking, and looking for `192.168.31.57` to reappear on the board on its own: an entry that comes back without the
board having asked anything means the stack saw the request, and then the reply is the broken half.

`arp -A` (the announcement that would have refreshed the PC's cache the way the boot job does at boot) does not exist in this
macOS build - it prints the `usage: arp [-n] [-i interface] hostname` line - and `ifconfig en0 -alias` followed by re-adding
the same address did not bring the PC's path back either. At 02:53 the round's hard-reset leg took over, and from 02:54 the
tablet is gone from the USB bus as well: no fastboot, no ADB, no CDC-ACM, and the round's slot re-arm is waiting on a console
that is not answering.
