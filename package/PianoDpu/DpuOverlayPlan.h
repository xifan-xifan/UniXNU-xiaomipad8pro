// SPDX-License-Identifier: GPL-2.0-or-later
#pragma once
#include "DpuHw.h"

namespace pianodpu::overlay {

constexpr int32_t kSeam = kPanelWidth / 2;
constexpr unsigned kNoPipe = kPipeCount;
constexpr uint32_t kNoSource = 0xc0c0;
constexpr uint32_t kBaseFetch = (1u << kPipes[0].activeBit) | (1u << kPipes[1].activeBit);
constexpr uint32_t kOpaqueBlend = 0x100, kPremultipliedBlend = 0x600, kFullForegroundAlpha = 0x03ff0000;
// ABL stages the base src-over-dst (op 2) with a 16-bit const alpha, where this file's own staging uses src (op 1)
// with a 10-bit one. Read off the panel on 2026-12-09 14:16 through machdep.piano_dpu_snapshot: the base stage is
// fg-src 00004140 op 00000400 alpha ffff0000. Both encodings leave an opaque layer, so the single-base test below
// takes either on the base stage and only the plan's own words anywhere else.
constexpr uint32_t kBootOpaqueBlend = 0x400, kBootForegroundAlpha = 0xffff0000;
constexpr uint32_t kMixerSideMask = 1u << 31;
constexpr uint32_t kVigMaxLineWidth = 8192; // SM8750 catalog
constexpr uint32_t kScaleLimit = 4;

struct Rect {
  int32_t x = 0, y = 0, w = 0, h = 0;
  constexpr bool operator==(const Rect &) const = default;
  constexpr int64_t right() const { return int64_t(x) + w; }
  constexpr int64_t bottom() const { return int64_t(y) + h; }
};
constexpr bool inside(Rect r, uint32_t width, uint32_t height)
{
  return r.x >= 0 && r.y >= 0 && r.w > 0 && r.h > 0 && r.right() <= width && r.bottom() <= height;
}
// Conservative integer/even rectangle policy.
constexpr bool even(Rect r) { return ((r.x | r.y | r.w | r.h) & 1) == 0; }

struct Geometry {
  Rect src, dst;
  uint32_t width = 0, height = 0;  // source plane extent
};
constexpr bool valid(Geometry g)
{
  return inside(g.src, g.width, g.height) && inside(g.dst, kPanelWidth, kPanelHeight) &&
         g.width <= 8192 && g.height <= 8192 && g.src.w == g.dst.w && g.src.h == g.dst.h &&
         even(g.src) && even(g.dst);
}

struct Topology {
  // A surveyed, exclusive video CTL with LM0/LM1 and VIG0/VIG1 at the same stage in both mixers.
  bool qualified = false;
  unsigned baseStage = 0;  // 0 = background, 1..11 = foreground indices 0..10
};

struct PipeRect {
  unsigned pipe = kNoPipe;
  Rect src, dst;  // dst is in the paired mixer's panel coordinates, including on the right
  bool scaler = false;
  constexpr bool used() const { return pipe < kPipeCount; }
  static constexpr uint32_t word(int32_t high, int32_t low) { return (uint32_t(high) << 16) | uint32_t(low); }
  constexpr uint32_t srcSize() const { return word(src.h, src.w); }
  constexpr uint32_t srcXY() const { return word(src.y, src.x); }
  constexpr uint32_t outSize() const { return word(dst.h, dst.w); }
  constexpr uint32_t outXY() const { return word(dst.y, dst.x); }
};

constexpr bool scaleAxis(uint32_t src, uint32_t dst)
{
  return src && dst && src <= uint64_t(dst) * kScaleLimit && dst <= uint64_t(src) * kScaleLimit;
}

constexpr bool valid(PipeRect r, uint32_t width, uint32_t height)
{
  if (!r.used() || !inside(r.src, width, height) || !inside(r.dst, kPanelWidth, kPanelHeight))
    return false;
  if (!r.scaler)
    return r.src.w == r.dst.w && r.src.h == r.dst.h && even(r.src) && even(r.dst);
  return kPipes[r.pipe].vig && r.src.w <= int32_t(kVigMaxLineWidth) &&
         scaleAxis(uint32_t(r.src.w), uint32_t(r.dst.w)) && scaleAxis(uint32_t(r.src.h), uint32_t(r.dst.h));
}

struct BaseSize {
  uint32_t width = 0, height = 0;
  constexpr bool operator==(const BaseSize &) const = default;
  constexpr bool scaled() const { return width || height; } // empty selects inherited geometry
};

constexpr PipeRect baseRect(unsigned side, BaseSize size = {})
{
  const Rect out{int32_t(side) * kSeam, 0, kSeam, kPanelHeight};
  if (!size.scaled())
    return {side, out, out};
  const int32_t left = int32_t(size.width / 2);
  const Rect src{side ? left : 0, 0, side ? int32_t(size.width) - left : left, int32_t(size.height)};
  return {side, src, out, true};
}

constexpr bool validBaseSize(BaseSize size)
{
  return scaleAxis(size.width, kPanelWidth) && scaleAxis(size.height, kPanelHeight) &&
         (size.width != kPanelWidth || size.height != kPanelHeight) &&
         valid(baseRect(0, size), size.width, size.height) && valid(baseRect(1, size), size.width, size.height);
}

// The boot splash carve-out is the CPU compositor's scanout backing. Keep a
// trailing guard for burst reads. A native-width pitch can be reused on upscale.
constexpr uint32_t scaledStride(BaseSize size)
{
  if (!validBaseSize(size)) return 0;
  const uint32_t stride = size.width <= kPanelWidth && size.height <= kPanelHeight ?
                          kSplashStride : (size.width * 4 + 127) & ~127u;
  return uint64_t(stride) * size.height <= kSplashBytes - 4096 ? stride : 0;
}

struct BlendStage {
  uint32_t source = kNoSource;
  uint32_t op = 0;
  uint32_t constAlpha = 0;
};

struct Mixer {
  uint32_t opMode = 0;  // SPLIT_LEFT_RIGHT under kMixerSideMask
  uint32_t bgSource = kNoSource;
  BlendStage fg[kLmStages] = {};
};

struct Plan {
  bool ok = false;
  unsigned baseStage = 0;
  PipeRect base[2], overlay[2];
  Mixer lm[2];
  uint32_t fetchActive = 0, pipeActive = 0, layerActive = 0, flush = 0;
};

constexpr uint32_t fetchBit(unsigned pipe) { return 1u << kPipes[pipe].activeBit; }
constexpr uint32_t flushBit(unsigned pipe) { return 1u << kPipes[pipe].flushBit; }
constexpr uint32_t sourceByte(PipeRect r)
{
  if (!r.used()) return 0xc0;
  const Pipe &p = kPipes[r.pipe];
  return (p.vig ? 0x40u : 0u) | p.id;  // solo/rect 0
}
constexpr uint32_t sourceWord(const PipeRect (&r)[2])
{
  // A single source occupies the first byte on either mixer. For a split, left precedes right.
  if (!r[0].used()) return 0xc000 | sourceByte(r[1]);
  return sourceByte(r[0]) | (sourceByte(r[1]) << 8);
}

constexpr unsigned kCursorPipe = 8, kCursorStage = 6;
constexpr uint32_t kCursorFetch = fetchBit(kCursorPipe), kCursorFlush = flushBit(kCursorPipe);
constexpr uint32_t kCursorStageFlush = kCursorFlush | (1u << 17) | (1u << kLmFlushBit[0]) | (1u << kLmFlushBit[1]);
constexpr uint32_t kCursorSource = 0xc000 | sourceByte(PipeRect{kCursorPipe, {}, {}});
constexpr uint32_t kCursorBlendConstant = kPremultipliedBlend | (1u << 30);  // v12 color_out3, foreground taken from the stage constant
constexpr uint32_t kCursorBlendPixelAlpha = (kCursorBlendConstant & ~(3u << 8)) | (1u << 8);  // foreground 2 (the constant) to 1 (the pixels' own)
// The stage constant is full scale, so the quad is opaque whatever the glyph carries in alpha. The glyph's transparent margin keeps
// older drawings of the arrow, which is what the panel showed as pointer fragments over the dock (2026-12-12). The plane's own alpha
// is the default from ul258 on; kPianoDpuCursorProbeBlendConst puts the constant back for a live comparison.
constexpr uint32_t kCursorBlend = kCursorBlendPixelAlpha;

// A split mixer pair shares its source coordinate space. Keeping the
// selector on both LMs lets the cursor cross the seam with an SSPP-only flush.
constexpr PipeRect cursorRect(Rect glyph, int32_t x, int32_t y)
{
  const int64_t left = int64_t(x) + glyph.x, top = int64_t(y) + glyph.y;
  const int64_t right = left + glyph.w, bottom = top + glyph.h;
  const int64_t l = left < 0 ? 0 : left, t = top < 0 ? 0 : top;
  const int64_t r = right > kPanelWidth ? kPanelWidth : right;
  const int64_t b = bottom > kPanelHeight ? kPanelHeight : bottom;
  if (l >= r || t >= b) return {};
  const int32_t w = int32_t(r - l), h = int32_t(b - t);
  return {kCursorPipe, {int32_t(l - x), int32_t(t - y), w, h}, {int32_t(l), int32_t(t), w, h}};
}

// freeFetch uses CTL_FETCH_PIPE_ACTIVE bit numbering. Both used members of a pair must be leased.
// The caller may count already-owned overlay pipes as free for transition to another frame.
constexpr Plan makePlan(Topology path, uint32_t freeFetch = 0, const Geometry *g = nullptr, BaseSize size = {})
{
  if (!path.qualified || path.baseStage > kLmStages || (g && (!valid(*g) || path.baseStage == kLmStages)) ||
      (size.scaled() && !validBaseSize(size)))
    return {};

  Plan out;
  if (g) {
    const bool left = g->dst.x < kSeam, right = g->dst.right() > kSeam;
    // Prefer unscaled DMA, then the remaining VIG pair. Reserve the cursor-specific DMA4/5.
    constexpr unsigned pairs[][2] = {{4, 5}, {6, 7}, {2, 3}};
    for (const auto &pair : pairs) {
      const uint32_t needed = (left ? fetchBit(pair[0]) : 0) | (right ? fetchBit(pair[1]) : 0);
      if ((freeFetch & needed) != needed) continue;
      const int32_t leftWidth = left && right ? kSeam - g->dst.x : left ? g->dst.w : 0;
      if (left)
        out.overlay[0] = {pair[0], {g->src.x, g->src.y, leftWidth, g->src.h},
                                  {g->dst.x, g->dst.y, leftWidth, g->dst.h}};
      if (right)
        out.overlay[1] = {pair[1], {g->src.x + leftWidth, g->src.y, g->src.w - leftWidth, g->src.h},
                                  {g->dst.x + leftWidth, g->dst.y, g->dst.w - leftWidth, g->dst.h}};
      break;
    }
    if (!out.overlay[0].used() && !out.overlay[1].used()) return {};
  }

  out.ok = true;
  out.baseStage = path.baseStage;
  out.fetchActive = kBaseFetch;
  out.layerActive = 3;  // LM0 and LM1
  out.flush = (1u << 17) | (1u << kLmFlushBit[0]) | (1u << kLmFlushBit[1]) | flushBit(0) | flushBit(1);
  for (unsigned side = 0; side < 2; ++side) {
    out.base[side] = baseRect(side, size);
    if (out.overlay[side].used()) {
      out.fetchActive |= fetchBit(out.overlay[side].pipe);
      out.flush |= flushBit(out.overlay[side].pipe);
    }
  }
  out.pipeActive = out.fetchActive;
  for (unsigned side = 0; side < 2; ++side) {
    Mixer &lm = out.lm[side];
    lm.opMode = side ? kMixerSideMask : 0;
    if (path.baseStage)
      lm.fg[path.baseStage - 1] = {sourceWord(out.base), kOpaqueBlend, kFullForegroundAlpha};
    else
      lm.bgSource = sourceWord(out.base);
    if (out.overlay[side].used())
      lm.fg[path.baseStage] = {sourceWord(out.overlay), kPremultipliedBlend, kFullForegroundAlpha};
  }
  return out;
}

struct Transition {
  uint32_t flush = 0;
  uint32_t retiredFetch = 0;  // ownership may be released after this transition latches
};
constexpr Transition transition(const Plan &shown, const Plan &next)
{
  if (!next.ok) return {};
  Transition t{next.flush, shown.fetchActive & ~next.fetchActive};
  for (const Pipe &p : kPipes)
    if (t.retiredFetch & (1u << p.activeBit)) t.flush |= 1u << p.flushBit;
  return t;
}

// The live compositor can reconstruct only slot 0 and a cursor. A new
// fullscreen surface in any other slot is not a base-plane handoff. The
// cursor argument covers the desktop's normal state: slot 1 may stay active
// through a slot 0 swap (the glyph is this driver's own stage, not pixels
// inside the surface) only when it is asked for explicitly and this swap
// leaves it alone - a change in bit 1 is the pointer moving, and that job
// belongs to the composed path, which latches the glyph and the frame under
// one CTL transaction.
constexpr bool singleBaseSwap(uint32_t active, uint32_t changed, bool cursorQuiet = false)
{
  if (cursorQuiet && active == 3) return (changed & 1u) && !(changed & 2u) && !(changed >> 4);
  return active == 1 && (changed & 1u) && !(changed >> 4);
}

// Which single-base check refused, with the register it read and the two words that disagreed. which: 1 the CTL the plan
// runs on, 2 another CTL claims part of it, 3 the mixer's own words, 4 a blend stage, 5 the pipe's geometry.
struct MatchMiss { uint32_t which = 0; uint64_t addr = 0; uint32_t want = 0, got = 0; };

// Match the inherited single-plane crossbar without staging any LM writes, and name the first word that disagrees.
template<class Read>
bool matchesSingleBaseDetail(const Plan &base, unsigned ctl, Read rd, uint32_t allowedPending, uint32_t reservedFetch,
                             MatchMiss *miss)
{
  const auto record = [&](bool bad, uint32_t which, uint64_t addr, uint32_t want, uint32_t got) {
    if (!bad) return false;
    if (miss && !miss->which) { miss->which = which; miss->addr = addr; miss->want = want; miss->got = got; }
    return true;
  };
  const auto one = [&](uint64_t addr, uint32_t want, uint32_t which) {
    const uint32_t got = rd(addr);
    return record(got != want, which, addr, want, got);
  };
  const auto masked = [&](uint64_t addr, uint32_t mask, uint32_t which) {
    const uint32_t got = rd(addr) & mask;
    return record(got != 0, which, addr, 0, got);
  };
  if (!base.ok || ctl >= kCtlCount) return false;
  for (unsigned i = 0; i < kCtlCount; ++i) {
    const uint64_t b = kMdp + kCtlBase + i * kCtlStride;
    if (i == ctl) {
      if (one(b + kCtlIntfActive, 6, 1) || one(b + kCtlFetchActive, base.fetchActive, 1) ||
          one(b + kCtlPipeActive, base.pipeActive, 1) || one(b + kCtlLayerActive, base.layerActive, 1) ||
          one(b + kCtlWbActive, 0, 1) || one(b + kCtlCwbActive, 0, 1) || masked(b + kCtlTop, 1u << 17, 1) ||
          masked(b + kCtlFlush, ~allowedPending, 1)) return false;
    } else if ((rd(b + kCtlIntfActive) & 6u) || (rd(b + kCtlLayerActive) & base.layerActive) ||
               ((rd(b + kCtlFetchActive) | rd(b + kCtlPipeActive)) & (base.fetchActive | reservedFetch))) {
      record(true, 2, b, 0, rd(b + kCtlIntfActive));
      return false;
    }
  }
  for (unsigned side = 0; side < 2; ++side) {
    const uint64_t lm = kMdp + kLmBase + side * kLmStride;
    const Mixer &m = base.lm[side];
    if (record((rd(lm + kLmOpMode) & kMixerSideMask) != m.opMode, 3, lm + kLmOpMode, m.opMode,
               rd(lm + kLmOpMode) & kMixerSideMask) ||
        one(lm + kLmOutSize, base.base[side].outSize(), 3) || one(lm + kLmBgSrcSel, m.bgSource, 3)) return false;
    for (unsigned i = 0; i < kLmStages; ++i) {
      const uint64_t stage = lm + lmStage(i);
      const BlendStage &fg = m.fg[i];
      if (one(stage + kLmFgSrcSel, fg.source, 4)) return false;
      if (fg.source == kNoSource) continue;
      const bool onBase = i + 1 == base.baseStage;
      const uint32_t op = rd(stage + kLmBlendOp), alpha = rd(stage + kLmConstAlpha);
      if (onBase) {
        if (record(op != kOpaqueBlend && op != kBootOpaqueBlend, 4, stage + kLmBlendOp, fg.op, op) ||
            record(alpha != kFullForegroundAlpha && alpha != kBootForegroundAlpha, 4, stage + kLmConstAlpha,
                   fg.constAlpha, alpha)) return false;
        continue;
      }
      if (record(op != fg.op, 4, stage + kLmBlendOp, fg.op, op) ||
          record(alpha != fg.constAlpha, 4, stage + kLmConstAlpha, fg.constAlpha, alpha)) return false;
    }
    const auto &rect = base.base[side];
    const uint64_t pipe = kMdp + kPipes[side].base;
    if (one(pipe + kMultirect, 0, 5) || one(pipe + kSrcSize, rect.srcSize(), 5) || one(pipe + kSrcXy, rect.srcXY(), 5) ||
        one(pipe + kOutSize, rect.outSize(), 5) || one(pipe + kOutXy, rect.outXY(), 5)) return false;
  }
  return true;
}

template<class Read>
bool matchesSingleBase(const Plan &base, unsigned ctl, Read rd, uint32_t allowedPending = 0, uint32_t reservedFetch = 0)
{
  return matchesSingleBaseDetail(base, ctl, rd, allowedPending, reservedFetch, nullptr);
}

// Logical equivalent for pre-v12 register dumps only. DPU 12 stages in the LM crossbar.
// Word order is LAYER, EXT, EXT2, EXT3, EXT4. None of these words is a DPU 12 write.
struct LegacyLayers {
  uint32_t word[5] = {};
};
constexpr LegacyLayers legacyLayers(const Plan &plan, unsigned mixer)
{
  if (!plan.ok || mixer > 1) return {};
  LegacyLayers result{{1u << 24}};  // border output
  // Single-rect stage fields for VIG0..3 and DMA0..3, in kPipes order.
  constexpr unsigned layerShift[] = {0, 3, 6, 26, 18, 21};
  constexpr unsigned extShift[] = {0, 2, 4, 6, 16, 18};
  const auto stage = [&](const PipeRect (&pipes)[2], unsigned code) {
    for (const PipeRect &r : pipes) {
      if (!r.used()) continue;
      if (r.pipe < 6) {
        result.word[0] |= (code & 7u) << layerShift[r.pipe];
        result.word[1] |= (code >> 3) << extShift[r.pipe];
      } else if (r.pipe < 8) {
        result.word[2] |= code << (4 * (r.pipe - 6));
      }
    }
  };
  stage(plan.base, plan.baseStage + 1);
  if (plan.overlay[mixer].used()) stage(plan.overlay, plan.baseStage + 2);
  return result;
}

}  // namespace pianodpu::overlay
