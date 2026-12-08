# The ESP round died demanding tables this unit never had, and the way back out did not need a hand on the tablet

## What the round did

`ul185-nogl.img` passed every host gate at 19:34 (`sha256 c74b0c8b62b469d0...`, daily args, image carriers, touch-flip), went
into ABL over the console, and seven minutes later `esp-write-round.ps1` reported:

    19:41:18 | FAIL-3 the write was refused or failed; nothing beyond the ESP was touched

`logs/ul185-flash.log` ends in a Python traceback, not a verdict:

    tooling/persist/maint-session.py:3085, in check_step
      s.need((head, tail) == (s.gpt['gpt-head.bin']['sha256'], s.gpt['gpt-tail.bin']['sha256']) ...)
    TypeError: 'NoneType' object is not subscriptable

`s.gpt` is `out/persistent/gpt.json` if that file exists, and on this machine it does not. The unit is not waiting for new
tables either - the map step had already said so, seven minutes earlier and four lines above where the crash happened:

    ok GPT copies are the known old (CRITICAL-BACKUP) or the new (gpt.json) tables: old

So `map` accepts the stock pair from the profile pins, records `gpt_state=old` and the two digests in the session state, and
`check` then demanded the `gpt.json` pair with a subscript that cannot fail politely. Any ESP-only round on this unit hits it,
which is why ul182, ul181 and ul180 got through: they went through `fastboot` (`-ViaFastboot`, the `erase esp` + raw-span path
at `esp-write-round.ps1:101-109`) and never entered `maint-session.py`.

## What the step does now

`check_step` compares against either known pair - `gpt.json`'s new tables or the pair the map step recorded for this unit - and
says which: `GPT = gpt.json's new tables or unchanged since the map step (old, 12710135635beee2)`. Having neither pair is a
refusal rather than a pass: `GPT: no pair to compare against - run map with gpt.json or profile stock_gpt pins`.
`tooling/persist/test-persist.py` and `test-pad2-session.py` on the build Mac are the gate for it; the first draft of the fix
compared only against the map step's pair and turned 17 of them red, which is the reason both pairs are accepted.

## Getting out of the maintenance image without a hand on the tablet

The round died with the board inside the maintenance RAM image, so nothing would have come back on its own. The path that
worked, in three commands from the host:

- the image runs telnetd on its fixed USB-link address, and `out/persistent/maint/prepared.json` says which address this unit
  baked in: `10.80.216.86`. `arp -a` on the `UsbNcm` link (host `10.80.216.85`) confirmed it was alive at 19:47;
- `python tooling/native/maint-shell.py 'uptime; command -v piano-maint' 15` answered with a root shell (`piano-maint#`), so the
  image was healthy and simply had no session left to drive it;
- `python tooling/native/maint-shell.py 'sync; piano-maint fastboot' 25` brought the unit into fastboot at 19:50:28, where
  `fastboot devices` saw it (`7ccdd855`).

From there the same image went on through the path ul182 had used: `esp-write-round.ps1 -ESP ul185-nogl.img -Expect
c74b0c8b... -Tag ul185b -FromAbl -ViaFastboot` - `erase esp`, flash the 266 MB span, and the board was back in macOS with
`live args` matching at 19:53:34 (exit 0). Nothing beyond the ESP was written in either attempt, and the retry budget was
healthy throughout (`slot-retry-count:a: 5`, `slot-successful:a: yes`).

## The thing ul185 was built to prove, proved

`piano-gpu-gl=0` removes `IOGLBundleName`/`IOGLESBundleName` from the accelerator's published personality
(`package/PianoA830/board/PianoA830.cpp:3394`), so libGFXShared enumerates no renderer and no CGL client reaches Apple's
`GLDDeviceRec::initWithDisplayMask` assert. Read off the running unit rather than from the boot line:

    ioreg -c AGXAccelerator -l | grep -i 'IOGLBundleName|MetalPluginName'
        "MetalPluginName" = "NativeAdrenoMetal"        (and no IOGLBundleName, no IOGLESBundleName)

It also settles a question the boot-args clip had raised: the entry's ADT tail is 1034 bytes, past the 1023-byte `boot-args`
clip, and the kernel still read all of it - `piano-boot-args: /chosen/piano-boot-args-macos (1035 bytes): 1034 bytes appended,
boot-args 1779 bytes (line 744)` - because the line carries `piano-long-boot-args=1`. What was wrong was the round's own
credential check, which grepped a resident capture that had not been attached during early boot; the argument had reached the
driver all along.

## The other thing this round caught: PowerShell drops double quotes on the way to ssh

Three instruments failed the same way within an hour, and none of them was the tablet. A remote command built as a
PowerShell string keeps its single quotes but loses its double quotes when PowerShell builds the native command line, so the
remote shell sees bare words:

- `safari-launch-probe.ps1` wrote its page with `printf "<html>..."`, so the markup arrived as redirections, the file was
  never created, every `open` failed, and the leg still said `VERDICT: PASS` because no crash report had appeared;
- its registry read `grep -E "IOGLBundleName|..."` ran as `grep -E IOGLBundleName` plus two commands, giving
  `sh: IOGLESBundleName: command not found` where the leg wanted to know whether the renderer was published;
- `HarnessCrashLine`, written the same way, answered `sh: -c: line 0: syntax error near unexpected token '('` for the ladder
  leg at 19:56:23.

The rule the fixes follow: remote commands carry no quoting of their own. Stage files with `scp`, match with `grep -E 'a|b'`
in doubled single quotes or with repeated `-e`, and bring the bytes back to be parsed here - an `.ips` is a header line over a
JSON body, and `tail -n +2` plus `ConvertFrom-Json` survives a wrapper that flattens newlines into spaces.
