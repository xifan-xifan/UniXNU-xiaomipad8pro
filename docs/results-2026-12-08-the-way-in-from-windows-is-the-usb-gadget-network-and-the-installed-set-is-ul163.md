# 2026-12-08 - the way in from Windows is the USB gadget's network, and the installed set has been ul163 since 23:06

Nothing here needed a key press, a reboot by hand, or a write outside this machine and `/var/tmp` on the tablet.

## The installed ESP is `ul163-upstream`, not the `ul141-gpuview` that `installed.json` still says

`logs/ul163a-flash.log` writes the ul163 span at 23:06:45 (`Writing 'esp' OKAY`), reports the slot afterwards as
`slot-retry-count:a: 5`, `slot-successful:a: yes`, and then sits in `wait-board` on `192.168.31.98` until it says `FAIL-4
board did not come back` at 23:18:30. The boot was fine - this file is being written from a desktop that image booted - and
the live line settles which one is installed: `kern.bootargs` carries `piano-video-vt=1`, which ul163 added and
`ul141-gpuview.json`'s `cmdlines` does not have.

| | image | SHA-256 |
|---|---|---|
| installed since 23:06 | `out/persistent/ul163-upstream.img` | `cb89e90dca91037f123e9c7d9d108693674bb51c1496896ba141e2a8fedd5144` |
| held rollback | `out/persistent/ul141-gpuview.img` | `26069e64dc73c0cea03fbb27ce5372fe2743ea9fd9a171b5062ac0f9be1bebec` |

`out/persistent/installed.json` is left as it is (it records a different fact, the image a build was based on); the
distinction belongs in this file rather than in a record that other tools read.

## The board answers ssh from this machine right now, without Wi-Fi

`networksetup -listallhardwareports` on the tablet: **Wi-Fi is en0**, and the gadget's network function is **en1** ("Ethernet
Adapter", `02:50:49:41:4e:02`). Windows binds that function as *UniXNU piano network* (`USB\VID_1209&PID_0001&MI_06`) and
reports it Up; with no DHCP server on either end both sides take a link-local address, and that is enough:

```
host$ powershell tooling/native/board-address.ps1          # 169.254.109.52 ssh2222=1
host$ ssh -p 2222 -i retained/backups/usb-dev-key/dev2 root@169.254.109.52   # Darwin 27.0.0
host$ scp -P 2222 ... 1044480 bytes -> /var/tmp: under a second, sha256 equal
```

So `Board` does not have to be a Wi-Fi lease. `tooling/native/board-address.ps1` asks the root pipe (which answers whatever
the network state is) for en1's address and checks port 2222, and `esp-write-round.ps1` now re-resolves while it waits:
`-Board` is only the first thing tried. That is the whole difference between ul163 reading as a failed flash and reading as
what it was - a good boot nobody could reach.

Two directions are not the same: tablet to Windows is refused (the firewall on a link-local profile answers "No route to
host"), Windows to tablet works, which is the direction every leg uses. Setting a static address on either side needs
elevation (`New-NetIPAddress` answers "拒绝访问" here), so the per-boot lookup is the mechanism, not a workaround.

## Why the round cannot see the tablet without Wi-Fi, and where the join actually stops

The join helper is not failing on credentials and is not scanning the wrong interface. From `/private/var/log/piano-wifi-join.log`,
attempt 231 of this boot:

```
interface attempt=231 present=1     power attempt=231 on=1
SET20 poll result=no-apple-generation
scan attempt=231 has_error=0 code=0 candidates=0        # scanForNetworksWithSSID on en0, the Wi-Fi interface
exit signal=SIGALRM
```

and `machdep.piano_wifi_join: not set`, while the driver's own ladder reached its list: `piano-wifi-level6 = step 629 the scan
is done ... 32 network(s)` and `piano-wifi-link = level 8 step 311 link up gen 2`. So the CoreWLAN view of that list is empty
at the moment CoreWiFi selects, which is the boundary `docs/drivers/wifi-toggle-rejoin.md` already documents as open: our side
transported the list, airportd's admission decision is the unknown. The AP is present and readable from this machine
(`Xiaomi_36A1`, BSSID `14:90:7a:d1:31:63`), so this is not an absent network.

## The clock is 12.46 days behind, and the fix is the argument ul14 carried

The live line has no `piano-rtc`, so the calendar falls back to `droidvm-utc=1795478400` - a build-time constant. Measured
against this machine: tablet `1795587806`, real `1796664192`, **1,076,386 s behind (12.46 d)**, at the right rate. `date -u -r`
prints the given time and leaves the clock where it was, so this is fixed from the boot arguments and nowhere else.
`artifacts/ARTIFACTS.md` already measured the pair `piano-rtc=1 piano-rtc-offset=1776516618` to **0.1 s**, and two reads of
tonight's boot (`excl-test.log`: counts 20142830 and 20143460 630 s apart, UTC 16:04:08 and 16:14:38) give the same offset to
the second, so the number transfers. `ul164-rtc` is ul163 with exactly that pair added.

## The fallback pusher, since the pipe is not a file transport

`tooling/native/win-push-file.py` was being rewritten to push `out/piano-wifi-join-native` when the pipe kept dying; scp makes
that moot, but the pipe stays as the way in when ssh is not there. What the rewrite settled:

- the staged length is read with `test $(wc -c < file) -ge N`, in the exit status, because the prompt redraw scatters ANSI
  escape letters through the reply text - the first group's `CNT` marker came back unreadable on this unit;
- BSD `base64` has no positional input file: `base64 -D file` answers usage and writes nothing, so it is `-D -i in -o out`;
- 4 KiB pushed end to end at 02:14 and read back with the same SHA-256 (`c8f5d0341d54...`), 4 s, and scp is what bulk uses.

## Not verified here

No ESP was written in this session; `ul164-rtc` is built but not run, and nothing in the "why the round cannot see the tablet"
section changes the Wi-Fi join itself.
