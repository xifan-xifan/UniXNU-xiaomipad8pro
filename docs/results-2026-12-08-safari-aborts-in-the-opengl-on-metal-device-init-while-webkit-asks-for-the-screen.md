# 2026-12-08 ? Safari aborts in the OpenGL-on-Metal device init while WebKit asks for the screen, and the abort is in the failure path

`/Users/piano/Library/Logs/DiagnosticReports/Safari-2026-12-08-165500.ips`, copied to `out/crashes/Safari-165500.ips`. The board had
booted into `ul182-cursor-flip` at 16:52:24; `ink-ladder-check.ps1` opened its page with `open -a Safari` at 16:54:54 and the panel
shot ten seconds later shows Safari's own crash sheet.

```
exception EXC_CRASH / SIGABRT, asi: libsystem_c.dylib -> abort() called
thread 0 (com.apple.main-thread)
  abort
  Metal                            MTLReleaseAssertionFailure +188
  AppleMetalOpenGLRenderer         GLDDeviceRec::initWithDisplayMask(unsigned) +2484
  AppleMetalOpenGLRenderer         gldCreateDevice +72
  libGFXShared / GLEngine          gfxInitializeLibrary, gliInitializeLibrary
  OpenGL                           CGLQueryRendererInfo +456
  WebCore                          WebCore::collectScreenPropertiesExceptForHDRState() +524
  WebKit                           WebKit::WebProcessPool::cachedScreenProperties() +40
  WebKit                           WebKit::WebProcessPool::platformInitializeWebProcess(...) +1104
  WebKit                           WebKit::WebProcessPool::initializeNewWebProcess(...) +3128
```

What it says:

- Nothing of ours is in the stack. The abort is Apple's: `GLDDeviceRec::initWithDisplayMask` failed, and `MTLReleaseAssertionFailure`
  fired inside the unwinding of that failed init (a Metal object released while still referenced). The question to answer is why the
  GL device refused to initialise against this display, not how to stop the abort.
- It is reached from WebKit's ordinary screen-property collection while a *new web process* is being initialised, so it is a
  launch-time path rather than anything the page did, and it is the reason the ink ladder could not be graded this round
  (`ink-ladder.py: marker found red=... blue=None` - the probe was not on screen because the browser was not there).
- The A/B switch for this already exists and is documented, and it is the cheap next experiment: `PianoA830` publishes
  `IOGLBundleName = AppleMetalOpenGLRenderer` unless `piano-gpu-gl=0` removes it again
  (`package/PianoA830/board/PianoA830.cpp`, `publishGl = bootArg("piano-gpu-gl", 1)`, and the same key read in the VM path of
  `Adreno830Start.cpp`; `docs/drivers/gpu-userspace.md` notes that with no GL renderers VLC's `caopengllayer` and mpv's `vo=gpu`
  cannot make a context, which is the cost of that arm).
- Related but distinct, already known: `docs/known-issues.md` lists windowed GL applications crashing at their first buffer swap.
  That one is a `SIGBUS` on the software path after refused shaders; this one is a `SIGABRT` before any window exists, so it should
  not be folded into that row.
- Question that decides the next move, cheap to answer on the bench: does the first `open -a Safari <page>` after a fresh boot crash
  every time, or only in this boot? One launch with a new `DiagnosticReports` entry answers it, and if it is every boot then the
  web-browsing legs of the checklist have been running on a browser that dies at process start and gets relaunched by the crash sheet.
