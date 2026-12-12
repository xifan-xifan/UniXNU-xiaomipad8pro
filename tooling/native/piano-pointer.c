// piano-pointer: what macOS thinks the pointer and the on-screen windows are, from the outside.
//
// The touch driver hands macOS an absolute pointer, so "the mouse is frozen" has two very different causes: the
// driver stopped sending, or WindowServer stopped moving/drawing the cursor. This reads the two things an owner
// cannot: the cursor's own coordinates and the on-screen window list, so a frozen pointer becomes a number that
// either changes under a dragging finger or does not, and an invisible window eating the events becomes visible.
//
//   piano-pointer once            one line: cursor position and the button states
//   piano-pointer watch [SEC]     one line every 200 ms for SEC (default 20) plus a summary of what moved
//   piano-pointer windows         the on-screen windows, top-most first, with layer, alpha and bounds
//   piano-pointer release         post the left (and right) button-up that macOS never got, which is what a stuck
//                                 "button held" state needs: the pointer is frozen because WindowServer is mid-drag.
//   piano-pointer sweep [SEC] [HZ]  move the cursor itself with CGWarpMouseCursorPosition along a horizontal path for
//                                 SEC (default 12) at HZ steps/s (default 60), reading the position back every step.
//                                 drag posts events, and a posted event that WindowServer ignores leaves the cursor
//                                 exactly where it was (measured on the tablet: 90 dragged events, cursor still 10,10),
//                                 which cannot grade a flip path at all. sweep puts the cursor where it asks, so the
//                                 DPU counters can be read while a cursor really is moving and nobody has to touch glass.
//   piano-pointer drag [X1 Y1 X2 Y2] [STEPS] [MS]
//                                 post a repeatable drag: button-down at the first pair, STEPS dragged events (default 90)
//                                 MS apart (default 16) to the second pair, button-up. The pointer-drag flicker report is
//                                 then something the panel counters can be read while, with no finger on the glass.
//
// once, watch and windows are read only. release posts button-ups, drag posts a drag; nothing else posts.
//
// Built on the Mac and copied over, because the tablet has no compiler:
//   scp piano-pointer.c mac-lan:Codex/piano-tools/
//   ssh mac-lan 'cd ~/Codex/piano-tools && clang -O2 -o piano-pointer piano-pointer.c \
//     -framework ApplicationServices && codesign -s - --force piano-pointer'
// then copy it to /usr/local/bin on the tablet: mac-amfi-launch-permissive=1 runs the ad-hoc signature.
//
// The stuck-button case is the one worth naming: the touch driver hands over an absolute pointer with three buttons,
// and if a lift is lost the button stays held. WindowServer then treats every later touch as part of one drag, so the
// pointer looks dead while nothing is actually wrong with the panel.
#include <ApplicationServices/ApplicationServices.h>
#include <CoreGraphics/CoreGraphics.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

static void printOnce(void) {
  CGEventRef e = CGEventCreate(NULL);
  if (!e) { printf("no window server connection (CGEventCreate failed)\n"); return; }
  CGPoint p = CGEventGetLocation(e);
  CFRelease(e);
  const bool left = CGEventSourceButtonState(kCGEventSourceStateHIDSystemState, kCGMouseButtonLeft);
  const bool right = CGEventSourceButtonState(kCGEventSourceStateHIDSystemState, kCGMouseButtonRight);
  const bool hleft = CGEventSourceButtonState(kCGEventSourceStateCombinedSessionState, kCGMouseButtonLeft);
  printf("cursor %.1f %.1f buttons left=%d right=%d held-left=%d\n", p.x, p.y, left, right, hleft);
}

static void watch(int seconds) {
  double lastX = -1e9, lastY = -1e9, minX = 1e9, maxX = -1e9, minY = 1e9, maxY = -1e9;
  int moves = 0, samples = 0, held = 0, fails = 0;
  for (int i = 0; i < seconds * 5; ++i) {
    CGEventRef e = CGEventCreate(NULL);
    if (!e) { ++fails; usleep(200000); continue; }
    CGPoint p = CGEventGetLocation(e);
    CFRelease(e);
    const bool left = CGEventSourceButtonState(kCGEventSourceStateCombinedSessionState, kCGMouseButtonLeft);
    ++samples;
    if (left) ++held;
    if (lastX > -1e8 && (p.x != lastX || p.y != lastY)) { ++moves; printf("move %.1f %.1f%s\n", p.x, p.y, left ? " held" : ""); }
    if (p.x < minX) minX = p.x;
    if (p.x > maxX) maxX = p.x;
    if (p.y < minY) minY = p.y;
    if (p.y > maxY) maxY = p.y;
    lastX = p.x; lastY = p.y;
    usleep(200000);
  }
  printf("watched %d samples in %d s: %d position changes, left held in %d of them, %d failed reads\n",
         samples, seconds, moves, held, fails);
  if (samples) printf("range x %.0f..%.0f  y %.0f..%.0f\n", minX, maxX, minY, maxY);
}

static void release(void) {
  printOnce();
  CGPoint where = CGPointZero;
  CGEventRef probe = CGEventCreate(NULL);
  if (probe) { where = CGEventGetLocation(probe); CFRelease(probe); }
  CGEventRef up = CGEventCreateMouseEvent(NULL, kCGEventLeftMouseUp, where, kCGMouseButtonLeft);
  CGEventRef rup = CGEventCreateMouseEvent(NULL, kCGEventRightMouseUp, CGPointZero, kCGMouseButtonRight);
  if (up) { CGEventPost(kCGHIDEventTap, up); CFRelease(up); }
  if (rup) { CGEventPost(kCGHIDEventTap, rup); CFRelease(rup); }
  usleep(200000);
  printf("after the button-ups:\n");
  printOnce();
}

// One drag, exactly the shape the owner makes by hand: a horizontal pull across the desktop, 16 ms a step so that
// every step is its own frame at 120 Hz. The coordinates are the panel's own points, and the pointer is left where
// the drag ended, so a follow-up read says whether WindowServer took the button-up.
static void drag(int argc, char **argv) {
  int nums[6] = {900, 1200, 2300, 1200, 90, 16};
  int got = 0;
  for (int i = 2; i < argc && got < 6; i++) {
    char *end = NULL;
    long v = strtol(argv[i], &end, 10);
    if (end && *end == '\0') nums[got++] = (int)v;
  }
  if (got == 1 || got == 2 || got == 3) { printf("drag wants coordinates in fours, or nothing for the default pull\n"); return; }
  const int steps = nums[4] > 0 ? nums[4] : 90;
  printf("dragging: ");
  printOnce();
  CGPoint a = CGPointMake(nums[0], nums[1]), b = CGPointMake(nums[2], nums[3]);
  CGEventRef down = CGEventCreateMouseEvent(NULL, kCGEventLeftMouseDown, a, kCGMouseButtonLeft);
  if (down) { CGEventPost(kCGHIDEventTap, down); CFRelease(down); }
  for (int i = 1; i <= steps; i++) {
    CGPoint p = CGPointMake(a.x + (b.x - a.x) * i / steps, a.y + (b.y - a.y) * i / steps);
    CGEventRef d = CGEventCreateMouseEvent(NULL, kCGEventLeftMouseDragged, p, kCGMouseButtonLeft);
    if (d) { CGEventPost(kCGHIDEventTap, d); CFRelease(d); }
    if (nums[5] > 0) usleep(nums[5] * 1000);
  }
  CGEventRef up = CGEventCreateMouseEvent(NULL, kCGEventLeftMouseUp, b, kCGMouseButtonLeft);
  if (up) { CGEventPost(kCGHIDEventTap, up); CFRelease(up); }
  printf("posted %d dragged events over %d ms: ", steps, steps * nums[5]);
  printOnce();
}

// A cursor that only moves when something moves it is no instrument at all, so this moves it: CGWarpMouseCursorPosition
// puts the hardware cursor on the path, a posted MouseMoved at the same point gives WindowServer the hover it would get
// from a device, and the read-back says whether the warp landed. The path is the desktop's own width at mid height, so it
// crosses nothing but wallpaper unless the owner left a window there.
static void sweep(int argc, char **argv) {
  int seconds = argc > 2 ? atoi(argv[2]) : 12;
  int hz = argc > 3 ? atoi(argv[3]) : 60;
  if (seconds < 1) seconds = 1;
  if (seconds > 120) seconds = 120;
  if (hz < 5) hz = 5;
  if (hz > 240) hz = 240;
  const CGRect desk = CGDisplayBounds(CGMainDisplayID());
  const double x0 = desk.origin.x + desk.size.width * 0.15, x1 = desk.origin.x + desk.size.width * 0.85;
  const double y = desk.origin.y + desk.size.height * 0.5;
  const int steps = seconds * hz, delay = 1000000 / hz, legsteps = hz / 2 + 1;
  int landed = 0, moves = 0;
  double lastX = -1e9;
  printf("sweep %d s at %d/s across %.0f..%.0f at y %.0f\n", seconds, hz, x0, x1, y);
  for (int i = 0; i < steps; ++i) {
    const int trip = i / legsteps, k = i % legsteps;
    const double f = (trip % 2 == 0) ? (double)k / legsteps : (double)(legsteps - k) / legsteps;
    const CGPoint p = CGPointMake(x0 + (x1 - x0) * f, y);
    CGWarpMouseCursorPosition(p);
    CGEventRef d = CGEventCreateMouseEvent(NULL, kCGEventMouseMoved, p, kCGMouseButtonLeft);
    if (d) { CGEventPost(kCGHIDEventTap, d); CFRelease(d); }
    CGEventRef e = CGEventCreate(NULL);
    if (e) {
      const CGPoint now = CGEventGetLocation(e);
      CFRelease(e);
      const double dx = now.x - p.x;
      if (dx < 0) { }
      if (dx > -3 && dx < 3) ++landed;
      if (lastX > -1e8 && now.x != lastX) ++moves;
      lastX = now.x;
    }
    usleep(delay);
  }
  printf("swept %d steps in %d s: %d read-backs, %d of them at a different x than the last\n", steps, seconds, landed, moves);
  printf("after the sweep: ");
  printOnce();
}

// Hover: warp and post a MouseMoved along a line, and never touch a button. This is how the dock's magnified-icon path gets
// exercised without a hand on the glass: a drag presses the button on the way in and launches whatever it crosses.
static void hover(int argc, char **argv) {
  if (argc < 6) { printf("hover wants x1 y1 x2 y2 [steps] [stepMs] [rounds]\n"); return; }
  const double x1 = atof(argv[2]), y1 = atof(argv[3]), x2 = atof(argv[4]), y2 = atof(argv[5]);
  const int steps = argc > 6 && atoi(argv[6]) > 0 ? atoi(argv[6]) : 60;
  const int stepMs = argc > 7 ? atoi(argv[7]) : 16;
  const int rounds = argc > 8 && atoi(argv[8]) > 0 ? atoi(argv[8]) : 1;
  int moves = 0;
  for (int r = 0; r < rounds; ++r) {
    for (int i = 0; i <= steps; ++i) {
      const double f = (r % 2 == 0) ? (double)i / steps : (double)(steps - i) / steps;
      const CGPoint p = CGPointMake(x1 + (x2 - x1) * f, y1 + (y2 - y1) * f);
      CGWarpMouseCursorPosition(p);
      CGEventRef d = CGEventCreateMouseEvent(NULL, kCGEventMouseMoved, p, kCGMouseButtonLeft);
      if (d) { CGEventPost(kCGHIDEventTap, d); CFRelease(d); ++moves; }
      if (stepMs > 0) usleep(stepMs * 1000);
    }
  }
  printf("hovered %d points over %.0f,%.0f .. %.0f,%.0f in %d round(s)\n", moves, x1, y1, x2, y2, rounds);
  printf("after the hover: ");
  printOnce();
}
static void windows(void) {
  CFArrayRef list = CGWindowListCopyWindowInfo(kCGWindowListOptionOnScreenOnly | kCGWindowListExcludeDesktopElements, kCGNullWindowID);
  if (!list) { printf("CGWindowListCopyWindowInfo failed\n"); return; }
  const CFIndex n = CFArrayGetCount(list);
  printf("%d on-screen windows, top-most first\n", (int)n);
  for (CFIndex i = 0; i < n && i < 24; ++i) {
    CFDictionaryRef w = (CFDictionaryRef)CFArrayGetValueAtIndex(list, i);
    int layer = 0, pid = 0;
    double alpha = 1.0;
    CFNumberRef l = (CFNumberRef)CFDictionaryGetValue(w, kCGWindowLayer);
    CFNumberRef p = (CFNumberRef)CFDictionaryGetValue(w, kCGWindowOwnerPID);
    CFNumberRef a = (CFNumberRef)CFDictionaryGetValue(w, kCGWindowAlpha);
    if (l) CFNumberGetValue(l, kCFNumberIntType, &layer);
    if (p) CFNumberGetValue(p, kCFNumberIntType, &pid);
    if (a) CFNumberGetValue(a, kCFNumberDoubleType, &alpha);
    CFStringRef name = (CFStringRef)CFDictionaryGetValue(w, kCGWindowOwnerName);
    CFStringRef title = (CFStringRef)CFDictionaryGetValue(w, kCGWindowName);
    CFDictionaryRef b = (CFDictionaryRef)CFDictionaryGetValue(w, kCGWindowBounds);
    CGRect r = CGRectZero;
    if (b) CGRectMakeWithDictionaryRepresentation(b, &r);
    char oname[128] = "-", tname[128] = "-";
    if (name) CFStringGetCString(name, oname, sizeof oname, kCFStringEncodingUTF8);
    if (title) CFStringGetCString(title, tname, sizeof tname, kCFStringEncodingUTF8);
    printf("layer %5d  pid %6d  alpha %.2f  %4.0fx%-4.0f at %4.0f,%-4.0f  %s  %s\n",
           layer, pid, alpha, r.size.width, r.size.height, r.origin.x, r.origin.y, oname, tname);
  }
  CFRelease(list);
}

int main(int argc, char **argv) {
  const char *mode = argc > 1 ? argv[1] : "once";
  if (!strcmp(mode, "watch")) {
    watch(argc > 2 ? atoi(argv[2]) : 20);
  } else if (!strcmp(mode, "release")) {
    release();
  } else if (!strcmp(mode, "sweep")) {
    sweep(argc, argv);
  } else if (!strcmp(mode, "hover")) {
    hover(argc, argv);
  } else if (!strcmp(mode, "drag")) {
    drag(argc, argv);
  } else if (!strcmp(mode, "windows")) {
    windows();
  } else {
    printOnce();
  }
  return 0;
}
