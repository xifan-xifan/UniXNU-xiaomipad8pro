# The route proof passed on the panel, and the cursor plane then refused a software cursor already on the panel

ul180 (`out/persistent/ul180-tcr2held.img`, `5d86fb42db97de65b07ae2d1b2aed3d6c9a56108ee714ab6cc8dce5f207987fd`, ESP span
`2582f1834b70c1bc51b13d2a8ebed38351fb35fa2d38c6a30c1a04b77dd7d38e`) wrote its ESP through fastboot at 14:23:10 and booted
14:23:49 with `live args: MATCH`; the pre marker read back unchanged, so the set is installed and running.

## The proof's own verdict

```
cursor route: want 00000061 1fa00000 00000009 00800020 00038061 00000044 00000002 00000800 (proved)
cursor route:  got 00000061 1fa00000 00000009 00800020 00038061 00000044 00000002 80020800 (sctlr ttbr0lo ttbr0hi tcr tcr2 mair0 s2cr smr)
```

TCR2 now says what `enableBank` wrote: `00038061`, the retained bits 5:6 included. `route-smmu` is gone from the refusals.
The plane does latch: `plane_swaps` went 2 -> 20 -> 22 and `plane_moves` 0 -> 14, with `refusals=none` at the first
measurement. So the route that had refused the DMA4 cursor plane since the plane existed is open.

## What refuses it now: `shadow`

The next pointer round measured `refusals=shadow=237` with `plane_moves` still 14 - every cursor job of the round was
refused, and the round's own `cursor:` line said 126 cursor-region copies with `last at (0, 0)` while 336 HID pointer
reports had reached the board. `cursorWork` returns `shadow` when `panel.cursor` is not empty (GopCompose.h:607), and
`commitJob` clears `panel.cursor` only when a base flip actually latches (GopCompose.h:690-694). A composed frame puts
the software glyph rect back on the panel, so a pointer move right after one is refused, `clearCursorPlane` runs, and the
plane only gets a request again across a flip. That is why the 14 moves arrive in bursts at flips rather than per move.

## The round was reading the wrong line

`cursor-plane-round.ps1` grepped any line containing `flip` and `mode:`, which also matches the one-time
`flip mode: software cursor fallback composed a frame into the boot framebuffer`. It then found no `plane_moves=` and
reported a plane that had moved 14 times as never moving. The grep now asks for `plane_moves=` itself, a missing stats
line is an INCONCLUSIVE verdict instead of a FAIL, and the settle waits past the reporter's 60 s reprint period.

## Two upstream-shaped changes compared and left out

`hlf1997` branch `fix/dpu-cursor-smmu-tcr2-sticky-bits` masks a `kTcr2Sticky = 0x60` where the route and `dpBankOwned`
read a bank back. That fixes the same refusal, but it compares a masked read against a value the hardware never had;
retaining the bits in `wantRegs`, as ul180 does, makes the installed value and the read-back equal everywhere at once,
including `dpBankOwned`, so their commit is not taken.

The same owner's `fix/gop-120hz-swap-wait-timeline` retires a busy `swap_wait` when `waitMode != 3/4` and
`int32_t(lastCompleted - swapID) >= 0`. The waits on this panel are `swap_wait(981, 0x80000001, 0) = 0xe00002d5` with
`last 980`: busy, mode 1, and the ID one *ahead* of the completed swap, so their condition does not hold here either.
Not taken; the observed pattern needs its own evidence before the wait is released early.
