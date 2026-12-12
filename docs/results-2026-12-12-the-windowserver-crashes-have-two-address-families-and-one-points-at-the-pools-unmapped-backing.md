# 2026-12-12 - the WindowServer crashes are two address families, and the one that still bites is the pool's unmapped backing

Board `7ccdd855`, `ul247-nobase.img`. Every report read from `/Library/Logs/DiagnosticReports` on the unit; nothing here is inferred
from a log line about a crash nobody captured.

## 1 What the reports say

Twenty-five `WindowServer-*.ips`. Since 2026-12-08 every one of them names a thread called **`native-metal-encode`** as one of the
crash's threads, and the exception is always `EXC_BAD_ACCESS (SIGSEGV) / KERN_INVALID_ADDRESS`. Four of them fault inside the Mesa
command-stream allocator:

    WindowServer-2026-11-25-140900  tu_cs_alloc=1 tu_emit_input_attachments=1
    WindowServer-2026-12-09-031328  tu_cs_alloc=1 tu_emit_input_attachments=1
    WindowServer-2026-12-11-081651  tu_cs_alloc=1 tu_emit_input_attachments=0
    WindowServer-2026-12-12-091011  tu_cs_alloc=1 tu_emit_input_attachments=1   # the 16:38 crash, see the bilibili result file

The newest one resolves, and this is the path every web page takes:

    EXC_BAD_ACCESS KERN_INVALID_ADDRESS at 0x00000081680f8df8   faultingThread 13 "native-metal-encode"
      NativeAdrenoMetal   encodeThread()::$_0::operator()()  ...::operator()
      NativeAdrenoMetal   EncodeBatch::add<-[NBEncoder endEncoding]...
      NativeAdrenoMetal   nmb_encoder_end / RenderCommandEncoder::end_encoding / RenderLowering::end_encoding
      NativeAdrenoMetal   RenderLowering::end_pass -> pass_steps::begin -> thunk cmd_begin_render_pass
      libvulkan_freedreno vk_common_CmdBeginRenderPass -> tu_CmdBeginRenderPass2<chip 8> -> tu_emit_subpass_begin
                          -> tu_set_input_attachments -> tu_emit_input_attachments -> tu_cs_alloc  <- fault

A Metal `endEncoding` is lowered into the *next* Vulkan render pass's `CmdBeginRenderPass`, and the fault happens while freedreno
reserves command-stream space to emit that pass's **input attachments**.

## 2 The addresses come in two families, and only one of them looks like running off a mapping

    0x0000000107a8a000  0x0000000108887000  0x0000000124bf7000  0x00000001257af000  0x0000000126eae000   page aligned, 4.4-4.9 GB
    0x0000007d20708ed8  0x0000007f26c2a358  0x0000008012becc38  0x0000008030b250f8
    0x00000081680f8df8  0x00000081c966d818  0x00000084f7424f18                                    unaligned, 0.50-0.56 TB

Five page-aligned faults inside a 4.4-4.9 GB band read like touching one page past the end of a mapping. The seven unaligned faults
all sit in a band of their own, 0x7d20708ed8 to 0x84f7424f18, which is not where macOS puts a heap and is not one page past anything
either - it is the shape of a base address that has become a pointer.

## 3 The hypothesis this points at, and why it is ours to test

While the fullscreen churn was running, the pool reported `pool=0/0M owned-unmapped=2215M owned-mapped=12M`: nearly 2.2 GB of buffer
held as **unmapped** backing against 12 MB mapped. The bookkeeping for exactly that state is in this tree, not in the pinned front
end - `package/PianoA830/adreno830/NativeAdrenoMemory.cpp`: the split counters at lines 248-251, the accessors that refuse an
unprepared buffer at 231 and 239, the release that moves bytes from mapped back to unmapped at 1195-1198, and the transition that
makes a buffer unmapped-and-write-combined at 1309. The Metal front end and `libvulkan_freedreno` are pinned
(`unixnu.lock` line 104, `pin."AdrenoMetal"`), so the fix, if the hypothesis holds, belongs where the mapping is handed to the
client, which is ours.

**Test**: every one of these crashes is a client CPU pointer into a buffer whose backing the pool had already returned to the
unmapped state. What would confirm it is a run where a client holds a mapped pointer while the pool moves the buffer, which needs a
reference or an epoch check around the accessor at 231, plus a counter for a dereference after the move. What would kill it is a
crash whose address provably lies inside a mapping that was live at fault time.

Not claimed: that `tu_cs_alloc` is at fault in more than four reports - the other recent crashes name the encode thread without
reaching that allocator, and those may be a second bug wearing the same clothes.

## 4 Classified: 25 reports, three kinds, and only one of them is still alive

Each report's faulting address, plus whether its crashing thread passes through `_platform_memmove` inside
`metal2vulkan_runtime::copied::CopiedBuffer`:

| kind | reports | address | frames | last seen |
| --- | --- | --- | --- | --- |
| copied-buffer overrun | 5 | page aligned, 4.4-4.9 GB | `_platform_memmove` from `CopiedBuffer` in `command_buffer` | 2026-12-08 20:43 |
| encode thread, foreign pointer | 7 | unaligned, 0.50-0.56 TB | `tu_cs_alloc`, once from `tu_emit_input_attachments` | 2026-12-12 09:10 |
| `EXC_CRASH` | 13 | - | an abort, no faulting address | 2026-12-06 06:49 |

The `vmRegionInfo` of one report per kind says the two pointer kinds are not the same failure. The copied-buffer one:

    0x126eae000 is not in any region.  Bytes after previous region: 1  Bytes before following region: 69632
      Untagged   126ead000-126eae000   [4K] r--/rw- SM=PRV
      GAP OF 0x11000 BYTES
      CoreAnimation 126ebf000-126ed7000 [96K] rw-/rw- SM=PRV

one byte past the end of a 4 KB read-only region, with a CoreAnimation buffer just past the gap - a length, not a lifetime. That kind
stopped after 2026-12-08, so whatever changed that week closed it, and it is worth naming so it cannot come back unnoticed.

The live kind says something else entirely:

    0x81680f8df8 is not in any region.
      UNUSED SPACE AT START
      UNUSED SPACE AT END

nothing on either side. That is not a mapping that lapsed in the middle of a populated range; the value never named a mapping this
process owned. It is still where the pool's unmapped-backing hypothesis is aimed, and the accessor guard around
`NativeAdrenoMemory.cpp:231` remains the way to settle it, but "stale mmap of a buffer we still hold" is now only one of two readings -
the other is a GPU-side address reaching a user-space dylib as if it were a CPU pointer. The 13 `EXC_CRASH` reports are a third,
separate story (twelve of them 30 s apart on 2026-12-02, which is a crash loop, not a fluke) and are not graded here.
