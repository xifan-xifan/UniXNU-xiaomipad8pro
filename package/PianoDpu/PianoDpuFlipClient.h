// SPDX-License-Identifier: GPL-2.0-or-later
#if __has_include(<cstdio>)
// The host tests include this header before their own <cstdio>. A kext TU has no C++ standard library headers at all:
// snprintf and size_t come from the kernel headers it includes first (package/common/PianoIrq.h is the precedent).
#include <cstdio>
#include <cstdint>
#include <cstddef>
#endif
// The PianoDpu service's flip interface (B1b, docs/drivers/dpu.md section 4.1), header only: no link dependency. The caller finds the
// service by its class name (IOService::serviceMatching("PianoDpu"), registered only with piano-dpu=2; flips served with piano-dpu=2) and calls
//   service->callPlatformFunction("PianoDpuFlip", false, request, handoff, nullptr, nullptr)
// with a PianoDpuFlipRequest. It returns kIOReturnSuccess when the request was understood; the outcome is request->result:
//   surface != nullptr   scan that IOSurface out directly: its pages are mapped into an IOVA window of the DPU's SMMU bank (once per
//                        surface), the CPU caches over the rows the DPU fetches are cleaned, the pipes that scan the boot framebuffer
//                        are pointed at it with one CTL flush, and the call returns once the hardware latched it (at the next frame,
//                        < 8.4 ms at 120 Hz; at most piano-dpu-latch ms). kPianoDpuFlipShown: on the panel now, the previous surface
//                        free. kPianoDpuFlipPaused asks the caller to keep the frame queued for wake. Other refusals use the boot
//                        framebuffer fallback (the caller copies the frame there and asks for it back with surface = nullptr).
//   surface == nullptr   back to the boot framebuffer (the caller has just copied a frame there): returns once latched, at once when it
//                        is on the panel already. kPianoDpuFlipShown.
// A failure on the hardware side (an SMMU fault, a missed latch, an underrun) puts the boot framebuffer back on the panel and the
// translation back as found, and every later request is refused (kPianoDpuFlipOff): the copy for the rest of the boot.
// Blocking (a latch wait): call it from a thread, never with a command gate or a spinlock held, never from an interrupt.
// NativeGopDisplay calls it from its copy thread, after the GPU's fence wait (native-gop-display-flip=1).
#ifndef PIANO_DPU_FLIP_CLIENT_H
#define PIANO_DPU_FLIP_CLIENT_H
#include <stdint.h>
#include "../include/PianoDisplayProducer.h"

#define kPianoDpuServiceClass "PianoDpu"
#define kPianoDpuFlipFunction "PianoDpuFlip"
#define kPianoDpuFlipVersion 1u

// Kernel-only readout for NativeGopDisplay. The callback runs outside the flip lock while the window's
// surface, wiring and CPU map are held. A null surface selects the boot framebuffer. kIOReturnBusy
// means the read must be discarded (changing or indeterminate scanout).
#define kPianoDpuScanoutFunction "PianoDpuScanout"
class OSObject;
class IOMemoryMap;
struct PianoDpuScanoutRequest {
  int (*read)(void *context, const OSObject *surface, IOMemoryMap *map, uint64_t offset, uint32_t stride);
  void *context;
  int error;                  // callback result
  bool allowTorn = false;     // keep the pixels even though the panel moved while they were read
};
// Optional second argument to PianoDpuScanout for the boot-gated snapshot diagnostic.
// A sample is available only when the corresponding try-lock succeeded.
enum class PianoDpuScanoutBusy : uint8_t { none, initialLock, finalLock, changed };
struct PianoDpuScanoutSample {
  bool available = false;
  bool surface = false;
  uint32_t base = 0, stride = 0, state = 0;
  uint64_t flips = 0, reshows = 0, toBoot = 0;
};
struct PianoDpuScanoutDiagnostics {
  PianoDpuScanoutBusy busy = PianoDpuScanoutBusy::none;
  PianoDpuScanoutSample before, after;
};
// Optional pointer-sized value in handoff. Legacy callers pass nullptr. Only pass this at a producer handoff with known completion.
constexpr uintptr_t kPianoDpuFlipProducerComplete = 1;
// Selects PianoDpuDirectRequest including for the shadow handoff. The
// legacy request and its producer handoff keep their existing ABI.
constexpr uintptr_t kPianoDpuFlipDirect = 2;
// Kernel-only splash handoff. Width, height and rowBytes describe the
// composed RGB pixels at the start of the inherited splash region.
constexpr uintptr_t kPianoDpuScalePrepare = 3, kPianoDpuScalePresent = 4;
constexpr uintptr_t kPianoDpuFlipCursor = 5;
constexpr uint32_t kPianoDpuCursorVersion = 2;
// PianoDpuCursorRequest used to report its ABI in the version word of the flip request it begins with, and PianoDpu read that word for
// both: its own entry against kPianoDpuCursorVersion, and the frame part of the job against kPianoDpuFlipVersion through checkSurface.
// Bumping the cursor's constant therefore refused the *frame* of every cursor job, which is what the first ul254 boot showed on the panel:
// 3191 cursor jobs refused with frame, the plane never shown once, 3192 frames copied instead of flipped. cursorVersion is the cursor's
// own word now, so the two versions can move apart; size still says which struct actually arrived.
constexpr char kPianoDpuCursorSwitch[] = "native-gop-display-cursor-plane";
constexpr uint32_t kPianoDpuScaleVersion = 3;
constexpr bool pianoDpuScalerEnabled(uint32_t arg) { return arg == 1; }
// Version 1 used a boolean producer flag. It must never be mistaken for a lease.
constexpr uint32_t kPianoDpuDirectVersion = 2;
constexpr unsigned kPianoDpuDirectDefault = 1;
constexpr bool pianoDpuDirectEnabled(uint32_t arg, bool autonomousRefresh, bool dynamicRefresh, unsigned dpStream)
{
  return arg == 1 && !autonomousRefresh && !dynamicRefresh && dpStream != 1 && dpStream != 2;
}

// K11 #6: the DPU's vsync as the display tick (NativeGopDisplay's GOP vblank timer and DP head poll, audit #37/#38).
// The caller hands its provider-less IOInterruptEventSource (PianoIrq.h workLoopSource's shape); while armed, PianoDpu
// keeps the requested INTF vsync bits of TOP INTR_EN on (besides its own flush-time enable) and its SPI 83 handler
// triggers the source on each of them (interruptOccurred from primary interrupt context: the action runs on the
// caller's work loop). kIOReturnOffline: the vsync interrupt is not live (piano-dpu-irq=0, storm, not serving) — the
// caller keeps its software timer (the bounded fallback; the caller's own miss guard disarms after three misses).
// An optional p3 on arm points to a caller-owned uint64_t. The ISR stores the latest absolute timestamp there before
// triggering the source. Its storage must live until disarm returns. Callers read it atomically and treat zero as absent.
#define kPianoDpuVblankFunction "PianoDpuVblank"
#define kPianoDpuVblankVersion 1u
// TOP0 INTR bits (DpuHw.h): INTF0's vsync (the DP head) 25, INTF1's (the panel) 27.
constexpr uint32_t kPianoDpuVsyncIntf0 = 1u << 25, kPianoDpuVsyncIntf1 = 1u << 27;
struct PianoDpuVblankRequest {
  uint32_t size;    // sizeof(PianoDpuVblankRequest)
  uint32_t version; // kPianoDpuVblankVersion
  uint32_t arm;     // 1 arm, 0 disarm; p2 is always this caller's IOInterruptEventSource * (its owner keeps it until
                    // after the disarm: the slot is matched by it, so two instances never take each other's slot)
  uint32_t mask;    // the vsync bits to arm (kPianoDpuVsyncIntf0 | kPianoDpuVsyncIntf1; others ignored)
  uint32_t outLive; // out: 1 while the vsync interrupt is live
};

enum PianoDpuFlipResult : uint32_t {
  kPianoDpuFlipShown = 0,     // latched: on the panel
  kPianoDpuFlipOff,           // not serving: piano-dpu-flip below 4, not ready yet, or off for the boot after a failure
  kPianoDpuFlipFormat,        // not 'BGRA' (8-bit): 'RGhA' half float, 'b3a8' and the rest are copied
  kPianoDpuFlipPlanes,        // a planar surface
  kPianoDpuFlipSize,          // smaller than the panel, or larger than a 32 MiB window
  kPianoDpuFlipStride,        // row bytes above 0xffff, below the panel's 12800, or not a multiple of 64
  kPianoDpuFlipAlign,         // the pixels' offset in the memory is not a multiple of 64
  kPianoDpuFlipMemory,        // the memory could not be prepared, listed (4 KiB pages inside XNU's RAM) or mapped
  kPianoDpuFlipSlots,         // no window free (all are on screen or pending)
  kPianoDpuFlipClean,         // required pixel clean failed
  kPianoDpuFlipLatch,         // the hardware did not latch: reverted, off for the boot
  kPianoDpuFlipFault,         // an SMMU fault: reverted, off for the boot
  kPianoDpuFlipUnderrun,      // an underrun: reverted, off for the boot
  kPianoDpuFlipVersionMismatch,
  kPianoDpuFlipPaused,        // panel asleep or unsafe: keep the request and retry after wake
  kPianoDpuFlipPlan,          // unqualified crossbar or slot move
  kPianoDpuFlipFence,         // missing producer completion for this swap
  kPianoDpuFlipStale,         // the backing or seed changed since the handoff
  kPianoDpuFlipIndeterminate, // retain both backings; only a confirmed shadow handoff can retire them
  kPianoDpuFlipResults
};

// The panel's IOMFB work loop subscribes with a provider-less IOInterruptEventSource
// in p2. Status returns NotReady for a blanked scanout awaiting native pixels,
// and Offline for permanent quarantine. Complete is called by the copy worker.
constexpr char kPianoDpuScaleRecoveryFunction[] = "PianoDpuScaleRecovery";
enum class PianoDpuScaleRecovery : uintptr_t { status, attach, detach, complete };

struct PianoDpuFlipRequest {
  uint32_t size;              // sizeof(PianoDpuFlipRequest)
  uint32_t version;           // kPianoDpuFlipVersion
  // in (surface == nullptr: back to the boot framebuffer, the rest ignored)
  void *surface;              // the IOSurface (an OSObject): the window cache's key; retained while it has a window
  void *memory;               // its IOMemoryDescriptor (retained and prepared while it has a window)
  uint64_t offset;            // the pixels' offset in that memory (IOSurface base offset)
  uint64_t rowBytes, width, height;
  uint32_t format;            // the IOSurface pixel format, e.g. 'BGRA'
  uint32_t planes;            // its plane count (0 or 1 for 'BGRA')
  uint32_t copyUs;            // the caller's mean copy time so far (0: unknown): what a flip saves, for PianoDpu's log
  // out
  uint32_t result;            // PianoDpuFlipResult
  uint32_t latchUs;           // flush to latch
  uint32_t workUs;            // the CPU time of the flip itself (map, clean, program)
};

struct PianoDpuDirectRequest {
  PianoDpuFlipRequest flip;  // size == sizeof(PianoDpuDirectRequest); version == kPianoDpuDirectVersion
  uint32_t activeSlots, changedSlots;
  uint32_t seed;
  pianodisplay::Fence producer;
  // A trusted producer's retained OSObject. It excludes writers and keeps
  // the cache attributes stable for this exact backing and rendered seed.
  // It certifies successful GPU completion for the offered revision and the
  // opaque RGB SDR desktop contract. Exclusion survives GPU teardown.
  void *lease;
};

/* Which term of the request stopped it, 0 for a well-formed one. The single lease= refusal count hid this for six rounds: an
 * offer the display never accepted (a base with no recorded seed, or no active slot at all) and an offer the producer's proof
 * refused looked identical, and the A830's own terms stayed at zero because nothing reached them. */
enum class PianoDpuLeaseRequestTerm : uint32_t {
  ok = 0, badVersion, badSize, noSurface, noMemory, noSeed, producerNotFresh, heldLease, noActiveSlot, count
};
constexpr const char *const kPianoDpuLeaseRequestTerms[unsigned(PianoDpuLeaseRequestTerm::count)] = {
  "ok", "version", "size", "no-surface", "no-memory", "no-seed", "producer-not-fresh", "lease-held", "no-active-slot"
};

constexpr PianoDpuLeaseRequestTerm pianoDpuLeaseRequestTerm(const PianoDpuDirectRequest &r)
{
  if (r.flip.version != kPianoDpuDirectVersion) return PianoDpuLeaseRequestTerm::badVersion;
  if (r.flip.size < sizeof(r)) return PianoDpuLeaseRequestTerm::badSize;
  if (!r.flip.surface) return PianoDpuLeaseRequestTerm::noSurface;
  if (!r.flip.memory) return PianoDpuLeaseRequestTerm::noMemory;
  if (!r.producer.fresh()) return PianoDpuLeaseRequestTerm::producerNotFresh;
  if (r.lease) return PianoDpuLeaseRequestTerm::heldLease;
  /* Not a validation term, both of these.
   *
   * no-seed: the unlock seed is a CPU-lock counter, and a desktop surface written only by the GPU has none - ul198 read
   * req-no-seed=632 with req-producer-not-fresh=0, which is the whole of six rounds of hits=0: the offer was refused before the
   * producer was asked because WindowServer's frame carries no unlock seed, not because a fence term said no. What certifies the
   * revision here is the producer fence: `covers()` before the acquisition, and NativeAdrenoDisplayLease::effective() re-reads it
   * and refuses a lease whose issued sequence no longer matches. Where a seed does exist it is still compared, at the display's
   * current() and the DPU's own, and a changed surface fails on its memory identity whatever the seed says.
   *
   * no-active-slot: with no slot marked active there is nothing to hand off, and the offer carries the seed and fence of slot 0
   * whatever that slot is holding. compositorHandoff() is the term that should say so.
   *
   * Both are counted, never refused here, so the verdict cannot drift. */
  return PianoDpuLeaseRequestTerm::ok;
}

constexpr const char *pianoDpuLeaseRequestTermName(PianoDpuLeaseRequestTerm term)
{
  return unsigned(term) < unsigned(PianoDpuLeaseRequestTerm::count)
           ? kPianoDpuLeaseRequestTerms[unsigned(term)] : "?";
}

inline bool pianoDpuValidLeaseRequest(const PianoDpuDirectRequest &r)
{
  return pianoDpuLeaseRequestTerm(r) == PianoDpuLeaseRequestTerm::ok;
}

enum class PianoDpuCursorOp : uint32_t { update, clear, displayOff, displayOn };
enum class PianoDpuCursorResult : uint32_t {
  shown, off, format, size, mapping, clean, route, readback, direct, scaled,
  paused, frame, shadow, latch, fault, underrun,
  // The route proof has six terms and said only "route" for all of them: ul177 read route=420 with plane_swaps=0 on the
  // tablet, which names the proof but not the term, so the next question cost a build cycle. Each term gets its own name.
  routeBase, routeCounter, routeBonded, routeSmmu, routePipe, routeOverlay, count
};
constexpr const char *kPianoDpuCursorResults[] = {
  "shown", "off", "format", "size", "mapping", "clean", "route", "readback", "direct", "scaled",
  "paused", "frame", "shadow", "latch", "fault", "underrun",
  "route-base", "route-counter", "route-bonded", "route-smmu", "route-pipe", "route-overlay"
};
static_assert(sizeof kPianoDpuCursorResults / sizeof *kPianoDpuCursorResults == unsigned(PianoDpuCursorResult::count));

// Every cursor refusal of this boot as `name=count` pairs, oldest kind first, so a reader learns which term held the DMA4 plane
// without another build cycle. The loop this replaces grew its offset from snprintf's would-be length, so once 512 bytes were full it
// stopped naming refusals while still reporting a nonzero total: a line could read route=420 and never name route-smmu. Here the cap
// belongs to the caller, names that do not fit are left out and counted, and the return value is that count (0: every name is there).
inline size_t cursorRefusalLine(const uint64_t *refused, size_t kinds, char *out, size_t cap)
{
  if (!out || !cap)
    return kinds;
  const size_t named = sizeof kPianoDpuCursorResults / sizeof *kPianoDpuCursorResults;
  size_t used = 0, omitted = 0;
  out[0] = 0;
  for (size_t i = 1; i < kinds && i < named; ++i) {
    if (!refused[i])
      continue;
    const int written = snprintf(out + used, cap - used, "%s%s=%llu", used ? "," : "", kPianoDpuCursorResults[i],
                                 static_cast<unsigned long long>(refused[i]));
    if (written < 0 || size_t(written) >= cap - used) {
      ++omitted;   // no room left for this name: say so rather than print half of it
      continue;
    }
    used += size_t(written);
  }
  return omitted;
}

// The optional frame and the cursor are latched under one CTL transaction.
// A null glyph surface hides it. The frame field starts with the shared ABI
// header; its result reports the legacy flip outcome when flipFrame is true.
struct PianoDpuCursorRequest {
  PianoDpuFlipRequest frame;
  PianoDpuFlipRequest glyph;
  PianoDpuCursorOp op = PianoDpuCursorOp::update;
  bool flipFrame = false, producerComplete = false, imageChanged = false;
  int32_t glyphX = 0, glyphY = 0, glyphW = 0, glyphH = 0, x = 0, y = 0;
  uint32_t glyphSeed = 0;
  PianoDpuCursorResult result = PianoDpuCursorResult::off;
  bool flushed = false, moved = false;
  bool usingBoot = false; // the base has returned to the splash, including after a watchdog revert
  bool newSurface = false, newSeed = false;
  uint32_t cacheMode = 0; // IOSurface's reported mode, 0 when unavailable
  // Version 2 (2026-12-12). The DMA4 cursor pipe is cold at boot - no boot stage ever programs it, unlike the pipe that shows the
  // frame - and the pointer comes off the glass sheared inside the plane's own read of the glyph (the composition of the same surface
  // is one clean arrow). probe says which of the pipe's words to program differently, so the candidates are switched one at a time from
  // the host instead of one image per guess; the two words after it say whether this job's glyph reached a D-cache clean, because the
  // flip path's clean counters only ever added up the frame's own cleans and said nothing about the cursor's.
  uint32_t cursorVersion = kPianoDpuCursorVersion;   // in: the cursor's own ABI word, not the flip request's version above it
  uint32_t probe = 0;     // in: kPianoDpuCursorProbe bits, 0 = the shipped programming
  uint32_t cleanUs = 0;   // out: microseconds the glyph's clean took, 0 when it did not run
  bool cleaned = false;   // out: the clean ran and reported success
};

// machdep.native_gop_cursor_probe's bits, handed unchanged in every cursor job. 0 is what every boot before this has run.
enum PianoDpuCursorProbe : uint32_t {
  kPianoDpuCursorProbeFormat = 1u << 0,       // SRC_FORMAT with SRCC3_EN cleared, the frame pipe's value
  kPianoDpuCursorProbeStrideWidth = 1u << 1,  // YSTRIDE0 from the glyph's own width instead of the surface's row pitch
  kPianoDpuCursorProbeStrideTwice = 1u << 2,  // YSTRIDE0 doubled
  kPianoDpuCursorProbeNoExt = 1u << 3,        // leave the three 0x100/0x120 words alone
  kPianoDpuCursorProbePipeRegs = 1u << 4,     // copy UBWC_STATIC, FETCH_CONFIG and QOS_CTRL from the pipe showing the frame
  kPianoDpuCursorProbeCleanTwice = 1u << 5,   // clean the glyph a second time with a barrier between
  kPianoDpuCursorProbeBbox = 1u << 6,         // draw the glyph's opaque bounds instead of the whole surface
  kPianoDpuCursorProbeAlphaSize = 1u << 7,    // program the alpha component's own triple like the colour one's
  kPianoDpuCursorProbeAlphaZero = 1u << 8,    // write those three words as zero instead
  kPianoDpuCursorProbeBlendAlpha = 1u << 9,   // the cursor's mixer stage blends with the plane's own alpha (the default since ul258)
  kPianoDpuCursorProbeBlendConst = 1u << 10   // back to the stage constant, the foreground every boot up to ul257 used
};

inline const char *pianoDpuFlipResultName(uint32_t r)
{
  static const char *const names[kPianoDpuFlipResults] = {"shown", "off", "format", "planes", "size", "stride", "align", "memory",
                                                           "slots", "clean", "latch", "fault", "underrun", "version", "paused",
                                                           "plan", "fence", "stale", "indeterminate"};
  return r < kPianoDpuFlipResults ? names[r] : "?";
}

// How a surface's memory is prepared (wired) by a driver that is not its only holder: PianoDpu for a window, NativeGopDisplay's copy
// for its kept map. XNU's IOGeneralMemoryDescriptor remembers a FIRST prepare of kIODirectionOut as "prepared read only" until the last
// complete, and refuses every later prepare that may write (kIODirectionNone: the memory's own direction, InOut for an IOSurface) with
// kIOReturnNotWritable and an "IOMemoryDescriptor ... prepared read only" report. So a read-only first holder locks the others out:
// 2026-11-15 (zcflip1, zcflip-nc1) PianoDpu's windows prepared WindowServer's three frames kIODirectionOut at the first flips, kept
// them for reuse, and every later copy of a frame failed to map (black for the rest of the boot). The rule: prepare with the memory's
// own direction; read-only only when that is refused (someone else made it read-only, or it cannot be written). prepare(readOnly)
// returns true on success. pianoPrepareNone: not prepared (nothing to complete).
enum PianoPrepared : uint8_t { pianoPrepareNone = 0, pianoPrepareShared, pianoPrepareReadOnly };
template <class Prepare>
inline PianoPrepared pianoPrepareSurface(Prepare prepare)
{
  if (prepare(false)) return pianoPrepareShared;
  if (prepare(true)) return pianoPrepareReadOnly;
  return pianoPrepareNone;
}

#endif
