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
//
// once, watch and windows are read only. release is the one mode that posts, and it posts only button-ups.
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
  } else if (!strcmp(mode, "windows")) {
    windows();
  } else {
    printOnce();
  }
  return 0;
}
