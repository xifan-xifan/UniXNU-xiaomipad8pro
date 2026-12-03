# 2026-12-03 09:35 the hold's whole chain answers from userspace, and the render server still never asks

## What is on the medium

`out/persistent/ul77-hold.img` `44fb40b879651bf541edb6864160625db76321d03e0c7b96ddab5cf953450600` replaced the ul76 image whose trust
cache had its module offsets four bytes late (f91f57c4). ul77 is the ul75 line with only the cache changed - boot line byte for byte the
same, kc/adt/seed unchanged, store `linux_data` LBA 117735999, seed `b2583ea517732505` - and its cache carries both plugin hashes, the
`d9d2f97d...` binary that was on Data and the `0a382abc...` one that carries patch 0014. `esp-write-round -Tag ul77hold` wrote it from
ABL, phase 4 saw the desktop, and `tooling/native/metal-bundle-swap.ps1` then put the 0014 bundle on Data (`swapped 0a382abc...`), so
this boot runs the frontend that was built to ask for the hold.

## What it measures

`machdep.piano_gpu_hold` on that boot: `display hold on: 6 tunnel connection(s), 0 outstanding, 0 tickets, 0 ends (0 with nothing held),
fence target 0`. Six processes have the tunnel open and none of them has ever taken a ticket. `daily-checks -Tag ul77hold` exits 0 with
that counter where the hold counter was before 0014, and the only hard FAIL in the table is still the presented cadence.

## The chain is not the problem

`tooling/native/assets/hold-path-test.m`, built on the Mac and run on the tablet as `/Users/Shared/WindowServer` - the name is what both
the frontend's gate and the kernel's `isRenderServer` look at - with its calling thread named
`com.apple.coreanimation.display.external-0`:

```
2026-12-02 17:27:00.999 WindowServer[3850:13818] native-metal: commits return before submission (display holds)
class NBCommandBuffer responds=1
call 0 -> 1 ... call 4 -> 1
after   display hold on: 9 tunnel connection(s), 1 outstanding, 6 tickets, 5 ends (0 with nothing held), fence target 6740
```

So on this boot, from a process named the way this board names its render server: `available()` passes every gate, the accelerator opens
with type 0x4149, a tunnel selector is admitted, the kernel hands out tickets, `commitAndWaitUntilSubmitted` returns YES without waiting
for submission, and `didSchedule` ends them. That is the whole mechanism, working, measured on the board. `commitAndWaitUntilSubmitted`
is also a selector macOS itself names - it appears in three files of this Mac's 27.2 `dyld_shared_cache_arm64e` - so the hook is not
invented for the VM guest.

What is left is the other half: the real WindowServer, running the same plugin, never gets there. Either another gate closes for it -
`available()` caches its verdict the first time a display-thread commit asks, and every gate answered the same plain false - or
CoreAnimation's display thread on this board does not make the call at all.

## What is next

Patch `0015-frontend-display-hold-name-the-gate-that-closed.patch` names the gate, with the IOReturn where there is one. The plugin with
it is CDHash `4eeb074d208b76fb9ef54d17efe878653349c88a` (sha256 `1ceca0dc0e2bd96fa1a8c52ee9d3233c2836fc65b75e1a37dff37e47cc2de391`),
merged into ul77's installed cache as `out/turnip-a830/update4/kernel.macho.trustcache` and carried by
`out/persistent/ul78-hold.img` `76ac3275e862fa148b877269a76b86c65ddeae75e55ce9c02b897a32d8b69d4f`. After the swap,
`log show --predicate 'eventMessage CONTAINS "display hold"'` names the gate or shows WindowServer printing the success line, and the
two answers send the work in different directions.

## Not true, and worth writing down

The ul76 round did not leave USB, fastboot and Wi-Fi behind because its trust cache was corrupt. The board was in ABL fastboot the whole
time with no cable on either host: at 09:05 it answered `fastboot devices` and all three console ports the moment the wire went back in,
and it has been reachable since. The off-by-four cache is real and is fixed; it was not the reason the tablet went silent.
