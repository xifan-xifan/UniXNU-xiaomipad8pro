# The owner proof asked for the same base and was refused the same way (ul196-directcomp)

Built on `mac-lan` from `58a20733`: `out/k27/kc-k27-native.bin` sha256 `33f6e0b52192ce372fbf57b93519fcb7e25b6d532bf2be43c86cd29e8a9a10ed`,
staged onto `ul188-contract120` with one argument added, `native-gop-direct-compression=2`, giving
`ul196-directcomp.img` sha256 `98cf9eb8760df86d6a276341d47682bf66af9224b6cd0acb9c0515f940d2bf8a`.

## Unattended write, no hand

`tooling/native/android-door-chain.ps1` (now with a `-Board` argument, because the Wi-Fi address was stale and the USB link-local
answered): `machdep.piano_bootflag=1` over the root pipe, launchd-timed `shutdown -r +1`, Android on adb at 09:44:01
(`OS3.0.309.0.WPYCNXM`), `adb reboot bootloader`, ABL fastboot on the wire at 09:44:14, then
`tooling/native/esp-write-round.ps1 -FromAbl`. The maintenance image re-read the span it wrote and reported the image's own
sha256 (`esp-check: 18 s`), and the ABL reported `slot-successful:a = yes`, `slot-retry-count:a = 5`. Two refusals on the way, both
tooling rather than the tablet: the chain was called with a path where `esp-write-round.ps1` wants the bare name, and the build
record `ul196-directcomp.json` had to be copied from the build host before the touch-flip gate could read `piano-touch-flip=2`.

## One boot, both proofs (logs/ul196ab-lease-ab.log)

| proof | hits | fallbacks | lease | cursor | plane moves | swaps flipped | WindowServer |
|---|---|---|---|---|---|---|---|
| 0 drain | +0 | +854 | +854 | +0 | 0 | 1497 | 1.9 % |
| 1 owner | +0 | +1233 | +1045 | +188 | 164 | 2351 | 2.3 % |

The owner proof is not the fix. It moved 188 requests past the lease term into the cursor term, and the panel plane moved 164 times
under it, but no request ever took a base: `hits` stayed 0 with a few hundred flips between the two stages. The counter the boot
offers, one `lease=` for the whole acquisition, cannot say which term refused - the frame not retired, the request's producer epoch
not the ring's, the VM refusing the backing, or the lease going stale between the two samples.

## What this round adds

`machdep.piano_adreno_display_lease_terms` (read-only) prints the term of every acquisition attempt since boot, in the order of
`NativeAdrenoDisplayLease.h`'s `Term`: `no-fence now-not-fresh target-not-fresh reset producer issued-behind completed-behind
order ring-not-drained vm backing late acquired`. `canAcquire` is now `acquireTerm(...)==termOk`, so the term and the verdict cannot
drift, and the host test asserts they agree over the samples it already covers.

- built, to be run: the histogram on the next boot, with the pointer round armed at `native-gop-direct-compression=2` and both
  proofs, which is the round that says whether the base is refused by a fence term or by the VM.


## Second read on the same boot: the offer, not the proof

`ul197-directcomp` (ESP `08895b04...`, KC `fd277b91...`) came up on the same unattended path at 10:50, `slot-successful:a = yes`. The first read of the new switch answers the question the A/B could not:

```
proof=0 no-fence=0 now-not-fresh=0 target-not-fresh=0 reset=0 producer=0 issued-behind=0 completed-behind=0 order=0 ring-not-drained=0 vm=0 backing=0 late=0 acquired=0
```

against `machdep.piano_dpu_direct_scanout` reading `hits=0 fallbacks=1635 lease=1628` with every other refusal term at 0. The display refused 1628 handoffs and the producer's proof was asked none of them. The only path through `native_adreno_display_lease()` that returns without a term is `pianoDpuValidLeaseRequest()`, so the offer itself - the seed and producer fence the display copies out of `job.scanout[0]`, refreshed only on the slot-change edge - is what has been failing since the switch existed, and the drain-vs-owner experiment was measuring a call that never happened.

`pianoDpuLeaseRequestTerm()` now names the field (`req-version`, `req-size`, `req-no-surface`, `req-no-memory`, `req-no-seed`, `req-producer-not-fresh`, `req-lease-held`), and `req-no-active-slot` counts an offer with `activeSlots == 0` without refusing it, because `directProducerReady()` calls that vacuously ready and `compositorHandoff()` is the term that should say so. Validation is `pianoDpuLeaseRequestTerm(...)==ok`, so the term cannot drift from the verdict.

- built, to be run: which `req-*` row carries those 1628 refusals on the next boot.


## Third read on the same boot, and the answer: the base has no unlock seed

The offer's own terms on `ul198-directcomp` (ESP `400a71d8...`, KC `8dacabca...`, up at 11:36):

```
req-no-seed=632  req-producer-not-fresh=0  req-no-active-slot=0  req-no-surface=0  req-no-memory=0  req-version=0  req-size=0
```

against `hits=0 fallbacks=698 lease=632`. So the request was well-formed except for one field: `seed`, which the display copies from `ioSurfaceUnlockSeed()` of the composed desktop surface. That counter is a **CPU lock** counter: a surface WindowServer renders on the GPU and never locks from the CPU keeps it at 0 forever, and `pianoDpuValidLeaseRequest` required `r.seed` non-zero. Every direct-scanout offer on this unit has therefore been refused at the door since the door existed, and `drain` versus `owner` was never asked - which is why six rounds read as "the proof is too strict".

What does certify the revision without a seed: the producer fence. `covers()` gates the acquisition, and `NativeAdrenoDisplayLease::effective()` re-reads it and refuses a lease whose `issued` sequence no longer matches, after the wiring and again after the latch. Memory identity (`IOMemoryDescriptor`, retained) is checked at both the display's and the DPU's `current()`, and where a surface *does* carry an unlock seed the equality check still runs - `0 == 0` was already equal there, so the staleness tests were never what blocked this.

`80aa162d` drops `r.seed` from validity and keeps the row as a counted-only one, so the boot still says how many leases are running on the fence alone; `5dc97f1e` extends the host test to a seedless offer standing on its fence and falling without one. `ul199-build.sh` is running from `5dc97f1e` (`~/Codex/kc-ul199.log`, started 11:41:09).

- built, to be run: `hits` leaving 0 on `ul199-directcomp`, with the pointer round and `machdep.piano_adreno_display_lease_terms`' `acquired` row as the witnesses, and the DPU's underrun/SMMU backstops checked on the same boot.
