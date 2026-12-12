// SPDX-License-Identifier: GPL-2.0-or-later
#pragma once
#include "DpuOverlayPlan.h"

namespace pianodpu::overlay {

constexpr uint32_t kCursorFormat = 0x000237ff, kCursorUnpack = 0x03020001, kCursorOpMode = 1u << 31;
constexpr uint64_t kCursorSspp = kMdp + kPipes[kCursorPipe].base;
constexpr uint32_t kCursorPixelExt[] = {0x100, 0x110, 0x120}; // C0, C1/C2, C3
constexpr uint32_t kCursorAlphaExt = kAlphaStart;             // the fourth component's start, size and extract

struct CursorTarget {
  PipeRect rect;
  uint32_t addr = 0, stride = 0, seed = 0;
  int slot = -1;
  bool pixelsChanged = false;
  // What the pipe's own words are programmed from, as the host's probe asked (PianoDpuFlipClient.h). set() checks its register
  // whatever it writes, so a probe flipped while the plane is shown has to reprogram those words or every later job would be refused
  // by a readback that no longer matches.
  uint32_t probe = 0;
  uint32_t format = kCursorFormat;
  bool extRegs = true;   // the three words at 0x100, 0x110 and 0x120
  unsigned copyFrom = kPipeCount;   // another pipe's UBWC_STATIC, FETCH_CONFIG and QOS_CTRL, or none
  unsigned alphaWords = 0;  // 0 leaves the alpha triple alone (every boot so far), 1 programs it, 2 zeroes it
  uint32_t blendOp = kCursorBlend;  // what the cursor's own mixer stage blends the plane with
  bool visible() const { return rect.used(); }
};

inline uint32_t cursorFlush(const CursorTarget &shown, const CursorTarget &next)
{
  if (shown.visible() != next.visible()) return kCursorStageFlush;
  if (!next.visible()) return 0;
  if (shown.blendOp != next.blendOp) return kCursorStageFlush;   // the stage's op is a stage write, not a pipe write
  return shown.addr != next.addr || shown.stride != next.stride || shown.seed != next.seed || next.pixelsChanged ||
         shown.probe != next.probe || shown.format != next.format || shown.extRegs != next.extRegs ||
         shown.rect.src != next.rect.src || shown.rect.dst != next.rect.dst || shown.alphaWords != next.alphaWords ? kCursorFlush : 0;
}

template<class Io>
bool cursorPipe(Io &io, const CursorTarget &shown, const CursorTarget &next)
{
  const uint64_t pipe = kCursorSspp;
  const auto set = [&](uint32_t reg, uint32_t value, bool changed) {
    if (changed) io.wr(pipe + reg, value);
    return io.rd(pipe + reg) == value;
  };
  const bool start = !shown.visible();
  const bool again = start || shown.probe != next.probe;   // the probed words, written again when the mask changed
  bool ok = set(kSrc0Addr, next.addr, start || shown.addr != next.addr);
  ok &= set(kSrc1Addr, 0, start);
  ok &= set(kSrc2Addr, 0, start);
  ok &= set(kSrc3Addr, 0, start);
  ok &= set(kYStride0, next.stride, start || shown.stride != next.stride);
  ok &= set(kYStride1, 0, start);
  ok &= set(kSrcSize, next.rect.srcSize(), start || shown.rect.srcSize() != next.rect.srcSize());
  ok &= set(kSrcXy, next.rect.srcXY(), start || shown.rect.srcXY() != next.rect.srcXY());
  ok &= set(kOutSize, next.rect.outSize(), start || shown.rect.outSize() != next.rect.outSize());
  ok &= set(kOutXy, next.rect.outXY(), start || shown.rect.outXY() != next.rect.outXY());
  if (next.extRegs)
    for (uint32_t ext : kCursorPixelExt) {
      ok &= set(ext, 0, start);
      ok &= set(ext + 4, 0, start);
      ok &= set(ext + 8, next.rect.srcSize(), start || shown.rect.srcSize() != next.rect.srcSize());
    }
  if (next.alphaWords) {   // SRC_FORMAT keeps SRCC3_EN set, so the fourth component has an extraction of its own to be told
    ok &= set(kCursorAlphaExt, 0, again);
    ok &= set(kCursorAlphaExt + 4, 0, again);
    ok &= set(kCursorAlphaExt + 8, next.alphaWords == 1 ? next.rect.srcSize() : 0u, again);
  }
  if (next.copyFrom < kPipeCount) {   // the pipe that shows the frame was left sane by the boot stages; DMA4 never was
    const uint64_t src = kMdp + kPipes[next.copyFrom].base;
    ok &= set(kUbwcStatic, io.rd(src + kUbwcStatic), again);
    ok &= set(kFetchConfig, io.rd(src + kFetchConfig), again);
    ok &= set(kQosCtrl, io.rd(src + kQosCtrl), again);
  }
  ok &= set(kMultirect, 0, start);
  ok &= set(kSrcFormat, next.format, again);
  ok &= set(kUnpack, kCursorUnpack, again);
  ok &= set(kOpMode, kCursorOpMode, again);
  return ok;
}

constexpr uint32_t withoutCursor(uint32_t sources)
{
  for (unsigned shift = 0; shift < 16; shift += 8)
    if (((sources >> shift) & 0xcfu) == kPipes[kCursorPipe].id)
      sources = (sources & ~(0xffu << shift)) | (0xc0u << shift);
  return sources;
}

// On unwind preserve any unrelated selector or active bit a changed route
// may now own. The two cursor selectors and the CTL fetch are removed together.
template<class Io>
void cursorStage(Io &io, uint64_t ctl, bool show, uint32_t op = kCursorBlend)
{
  constexpr uint64_t left = kMdp + kLmBase + lmStage(kCursorStage);
  constexpr uint64_t stages[] = {left, left + kLmStride};
  constexpr uint32_t activeRegs[] = {kCtlFetchActive, kCtlPipeActive};
  for (uint64_t stage : stages) {
    if (show) {
      io.wr(stage + kLmConstAlpha, kFullForegroundAlpha);
      io.wr(stage + kLmBlendOp, op);
    } else {
      const uint32_t source = io.rd(stage + kLmFgSrcSel);
      io.wr(stage + kLmFgSrcSel, withoutCursor(source));
    }
  }
  for (uint32_t reg : activeRegs) {
    const uint32_t active = io.rd(ctl + reg);
    io.wr(ctl + reg, show ? active | kCursorFetch : active & ~kCursorFetch);
  }
  if (show)
    for (uint64_t stage : stages) io.wr(stage + kLmFgSrcSel, kCursorSource);
}

template<class Io>
bool cursorStageReads(Io &io, uint64_t ctl, bool show, uint32_t op = kCursorBlend)
{
  for (unsigned side = 0; side < 2; ++side) {
    const uint64_t stage = kMdp + kLmBase + side * kLmStride + lmStage(kCursorStage);
    const uint32_t source = io.rd(stage + kLmFgSrcSel);
    if (!show) {
      if (source != withoutCursor(source) || source == UINT32_MAX) return false;
    } else if (source != kCursorSource || io.rd(stage + kLmBlendOp) != op ||
               io.rd(stage + kLmConstAlpha) != kFullForegroundAlpha) {
      return false;
    }
  }
  return ((io.rd(ctl + kCtlFetchActive) & kCursorFetch) != 0) == show &&
         ((io.rd(ctl + kCtlPipeActive) & kCursorFetch) != 0) == show;
}

} // namespace pianodpu::overlay
