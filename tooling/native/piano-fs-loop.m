// SPDX-License-Identifier: BSD-2-Clause-Patent
// The fullscreen leg, without a finger.
//
//   piano-fs-loop [-f clip] [-n toggles] [-p period-ms] [-w page-url] [-o log-path] [-s] [-d seconds]
//
// The owner's bilibili report of 2026-12-04 is about what a window does when it goes in and out of real fullscreen:
// the animation is slow, the page's own white controls stay invisible until the pointer is over them, and after a few
// toggles the sound is gone. Safari cannot be driven there by a script (WebKit refuses requestFullscreen without a
// gesture and System Events times out), so this probe owns the window and asks AppKit for the transition: a titled
// window holding either a playing AVPlayerLayer (-f, the audio/video leg) or a WKWebView (-w, the leg where the page's
// chrome has to survive over the clip), flipped in and out of fullscreen every period-ms, n times.
//
// One line per event, flushed, so a driver can put its own samples between the marks:
//   fs: start ...                       what will run
//   fs: toggle <k> issued at <ms>       AppKit asked, the transition belongs to WindowServer now
//   fs: entered fullscreen at <ms> WxH  the panel geometry it took
//   fs: exited fullscreen at <ms> WxH   back to the window
//   fs: beat <ms> dl=<frames/s> gpu=<lvl=.. mhz=..> pos=<s>   the presentation cadence this process sees, the GPU's own
//                                       level/clock, and the clip's position (a frozen pos with dl alive is an app-side
//                                       stall; dl collapsing with pos alive is the compositor or the panel)
//   fs: done toggles=<k> entered=<k> exited=<k>
// The display link is the panel's own cadence as seen from a client: WindowServer stops calling it when it stops
// presenting, which is what "the screen flickers while dragging" and "the animation is choppy" look like from inside.
//   tooling/native/piano-fs-loop -f /Users/Shared/piano-1080p30.mp4 -n 8 -p 4000 -s
#import <AppKit/AppKit.h>
#import <AVFoundation/AVFoundation.h>
#import <QuartzCore/QuartzCore.h>
#import <CoreVideo/CoreVideo.h>
#import <WebKit/WebKit.h>
#import <sys/sysctl.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <stdatomic.h>

static double startedAt = 0.0;
static FILE *runLog = NULL;   // -o: the run writes its own log, because a redirect through ssh + sudo + launchd is a
                            // chain of working directories that a detached job does not always own
static _Atomic long dlFrames = 0;

static double nowMs(void) {
  return ([[NSDate date] timeIntervalSince1970] - startedAt) * 1000.0;
}

static void say(NSString *fmt, ...) {
  va_list ap; va_start(ap, fmt);
  NSString *line = [[NSString alloc] initWithFormat:fmt arguments:ap];
  va_end(ap);
  printf("%s\n", [line UTF8String]); fflush(stdout);
  if (runLog) { fprintf(runLog, "%s\n", [line UTF8String]); fflush(runLog); }
}

static void gpuState(char *out, size_t len) {
  size_t sz = len - 1;
  out[0] = 0;
  if (sysctlbyname("machdep.piano_gpu_state", out, &sz, NULL, 0) != 0) { snprintf(out, len, "gpu=?"); return; }
  out[sz < len ? sz : len - 1] = 0;
  char *lvl = strstr(out, "lvl="), *mhz = strstr(out, "mhz=");
  char compact[64] = "";
  if (lvl && mhz) snprintf(compact, sizeof compact, "%.10s %.12s", lvl, mhz);
  else snprintf(compact, sizeof compact, "%.60s", out);
  snprintf(out, len, "%s", compact);
}

static CVReturn linkCallback(CVDisplayLinkRef link, const CVTimeStamp *now, const CVTimeStamp *when,
                             CVOptionFlags flagsIn, CVOptionFlags *flagsOut, void *ref) {
  (void)link; (void)now; (void)when; (void)flagsIn; (void)flagsOut; (void)ref;
  atomic_fetch_add(&dlFrames, 1);
  return kCVReturnSuccess;
}

@interface FsLoop : NSObject <NSWindowDelegate> {
  CVDisplayLinkRef _link;
}
@property(strong) NSWindow *window;
@property(strong) AVPlayer *player;
@property(strong) WKWebView *web;   // -C clicks land here, so the page sees a gesture WebKit accepts
@property(strong) NSTimer *toggler;
@property(strong) NSTimer *beater;
@property long issued, entered, exited;
@property bool full;
@property bool exitingFull;
@property double clickFx, clickFy;   // -C fx,fy: click this fraction of the web view each tick instead of asking AppKit
@property(copy) NSString *evalJs;    // -E js: run it and print what came back (to find a control's rect, for instance)
@property bool hold;   // -H: enter fullscreen once and stay there, so the shots land inside that state
@end

@implementation FsLoop
- (void)windowDidEnterFullScreen:(NSNotification *)n {
  self.full = true; self.entered++;
  NSRect f = self.window.frame;
  say(@"fs: entered fullscreen at %.0f %.0fx%.0f", nowMs(), f.size.width, f.size.height);
}
- (void)windowDidExitFullScreen:(NSNotification *)n {
  self.full = false; self.exited++;
  NSRect f = self.window.frame;
  say(@"fs: exited fullscreen at %.0f %.0fx%.0f", nowMs(), f.size.width, f.size.height);
}
- (void)clickWeb {
  // The page's own fullscreen button answers only to a gesture WebKit accepts. An event posted to the HID system never
  // reaches WindowServer on this machine, and Apple events do not either, but an event carrying this window's number goes
  // through AppKit straight into the web view - which is where the gesture flag is read. Element fullscreen (bilibili's
  // player container, not our window) is otherwise unreachable without a finger on the glass.
  NSView *v = self.web;
  if (!v || !self.window) { say(@"fs: click refused (no web view yet)"); return; }
  NSRect b = v.bounds;
  NSPoint loc = NSMakePoint(b.origin.x + self.clickFx * b.size.width, b.origin.y + self.clickFy * b.size.height);
  NSTimeInterval ts = [NSDate date].timeIntervalSinceReferenceDate;
  NSEvent *move = [NSEvent mouseEventWithType:NSMouseMoved location:loc modifierFlags:NSMouseMovedMask timestamp:ts
                                 windowNumber:self.window.windowNumber context:nil eventNumber:1 clickCount:0 pressure:0.0];
  NSEvent *down = [NSEvent mouseEventWithType:NSLeftMouseDown location:loc modifierFlags:0 timestamp:ts
                                 windowNumber:self.window.windowNumber context:nil eventNumber:2 clickCount:1 pressure:1.0];
  NSEvent *up = [NSEvent mouseEventWithType:NSLeftMouseUp location:loc modifierFlags:0 timestamp:ts + 0.02
                               windowNumber:self.window.windowNumber context:nil eventNumber:3 clickCount:1 pressure:0.0];
  if (!move || !down || !up) { say(@"fs: click refused (no event)"); return; }
  [v mouseMoved:move];
  [v mouseDown:down];
  [v mouseUp:up];
  say(@"fs: click issued at %.0f fx=%.2f fy=%.2f point=%.0f,%.0f view=%.0fx%.0f", nowMs(), self.clickFx, self.clickFy,
      loc.x, loc.y, b.size.width, b.size.height);
}
- (void)evalJs {
  if (!self.web || !self.evalJs.length) return;
  [self.web evaluateJavaScript:self.evalJs completionHandler:^(id result, NSError *error) {
    say(@"fs: eval at %.0f -> %@%@", nowMs(), result ? result : @"(nil)",
        error ? [NSString stringWithFormat:@" error=%@", error.localizedDescription] : @"");
  }];
}
- (void)toggle:(NSTimer *)t {
  if (self.clickFx >= 0) { [self clickWeb]; return; }
  if (self.hold) {
    // -H: enter fullscreen once and stay there. The round that asks whether the page keeps its own bars over the clip
    // in fullscreen has to survive the transition it just made, so the timer retires itself instead of counting down.
    [self.toggler invalidate]; self.toggler = nil;
    self.issued++;
    say(@"fs: hold %ld: entering fullscreen at %.0f and staying", self.issued, nowMs());
    [self.window toggleFullScreen:nil];
    return;
  }
  if (self.issued >= (long)[[t userInfo] integerValue]) { [self stop:nil]; return; }
  self.issued++;
  say(@"fs: toggle %ld issued at %.0f%s", self.issued, nowMs(), self.full ? @" (leaving)" : @" (entering)");
  [self.window toggleFullScreen:nil];
}
- (void)beat:(NSTimer *)t {
  long frames = atomic_exchange(&dlFrames, 0);
  char gpu[96]; gpuState(gpu, sizeof gpu);
  double pos = self.player ? CMTimeGetSeconds([self.player currentTime]) : -1.0;
  say(@"fs: beat %.0f dl=%.1f gpu=%s pos=%.2f", nowMs(), frames / 1.0, gpu, pos);
}
- (void)startLink {
  CVReturn rc = CVDisplayLinkCreateWithActiveCGDisplays(&_link);
  if (rc != kCVReturnSuccess) { say(@"fs: display link refused (%d), the beat reports only the GPU and the clip", rc); _link = NULL; return; }
  CVDisplayLinkSetOutputCallback(_link, linkCallback, NULL);
  CVDisplayLinkStart(_link);
}
- (void)stopLink {
  if (_link) { CVDisplayLinkStop(_link); CVDisplayLinkRelease(_link); _link = NULL; }
}
- (void)stop:(id)sender {
  [self.toggler invalidate]; self.toggler = nil;
  [self.beater invalidate]; self.beater = nil;
  if (self.full && !self.exitingFull) {
    // The round that holds fullscreen must not leave the unit sitting on a fullscreen Space: the next leg expects a desktop.
    self.exitingFull = true;
    say(@"fs: leaving fullscreen before the window closes at %.0f", nowMs());
    [self.window toggleFullScreen:nil];
    [NSTimer scheduledTimerWithTimeInterval:2.0 target:self selector:@selector(stop:) userInfo:nil repeats:NO];
    return;
  }
  say(@"fs: done toggles=%ld entered=%ld exited=%ld", self.issued, self.entered, self.exited);
  [NSApp terminate:nil];
}
@end

int main(int argc, const char *argv[]) {
  @autoreleasepool {
    startedAt = [[NSDate date] timeIntervalSince1970];
    NSString *clip = @"/Users/Shared/piano-1080p30.mp4";
    NSString *page = nil;
    long toggles = 6;
    double periodMs = 4000.0;
    bool sound = false;
    bool hold = false;
    double clickFx = -1, clickFy = -1;
    NSString *evalJs = nil;
    double deadline = 0.0;
    for (int i = 1; i < argc; ++i) {
      if (!strcmp(argv[i], "-f") && i + 1 < argc) clip = [NSString stringWithUTF8String:argv[++i]];
      else if (!strcmp(argv[i], "-w") && i + 1 < argc) page = [NSString stringWithUTF8String:argv[++i]];
      else if (!strcmp(argv[i], "-n") && i + 1 < argc) toggles = atol(argv[++i]);
      else if (!strcmp(argv[i], "-p") && i + 1 < argc) periodMs = atof(argv[++i]);
      else if (!strcmp(argv[i], "-d") && i + 1 < argc) deadline = atof(argv[++i]);
      else if (!strcmp(argv[i], "-o") && i + 1 < argc) { runLog = fopen(argv[++i], "a"); if (!runLog) printf("fs: cannot write %s\n", argv[i]); }
      else if (!strcmp(argv[i], "-s")) sound = true;
      else if (!strcmp(argv[i], "-H")) hold = true;
      else if (!strcmp(argv[i], "-C") && i + 1 < argc) { double fx = -1, fy = -1; if (sscanf(argv[++i], "%lf,%lf", &fx, &fy) == 2 && fx >= 0 && fx <= 1 && fy >= 0 && fy <= 1) { clickFx = fx; clickFy = fy; } else { printf("-C wants a fraction pair like -C 0.5,0.4\n"); return 2; } }
      else if (!strcmp(argv[i], "-E") && i + 1 < argc) evalJs = [NSString stringWithUTF8String:argv[++i]];
      else { printf("usage: piano-fs-loop [-f clip] [-w page-url] [-n toggles] [-p period-ms] [-o log] [-d seconds] [-H] [-C fx,fy] [-E js] [-s]\n"); return 2; }
    }
    @autoreleasepool {
      [NSApplication sharedApplication];
      [NSApp setActivationPolicy:NSApplicationActivationPolicyRegular];
    }
    FsLoop *loop = [FsLoop new];
    loop.hold = hold; loop.clickFx = clickFx; loop.clickFy = clickFy; loop.evalJs = evalJs;
    NSRect rect = NSMakeRect(200, 160, 1100, 700);
    NSWindow *w = [[NSWindow alloc] initWithContentRect:rect
                                              styleMask:(NSWindowStyleMaskTitled | NSWindowStyleMaskClosable |
                                                         NSWindowStyleMaskResizable | NSWindowStyleMaskMiniaturizable)
                                                backing:NSBackingStoreBuffered defer:NO];
    [w setTitle:@"piano-fs-loop"];
    [w setDelegate:loop];
    loop.window = w;
    if (page) {
      WKWebViewConfiguration *cfg = [WKWebViewConfiguration new];
      cfg.mediaTypesRequiringUserActionForPlayback = WKAudiovisualMediaTypeNone;
      WKWebView *web = [[WKWebView alloc] initWithFrame:rect configuration:cfg];
      [w setContentView:web];
      [web loadRequest:[NSURLRequest requestWithURL:[page hasPrefix:@"/"] ? [NSURL fileURLWithPath:page]
                                                   : [NSURL URLWithString:page]]];
      loop.web = web;
    } else {
      AVURLAsset *asset = [AVURLAsset URLAssetWithURL:[NSURL fileURLWithPath:clip] options:nil];
      AVPlayerItem *item = [AVPlayerItem playerItemWithAsset:asset];
      loop.player = [AVPlayer playerWithPlayerItem:item];
      AVPlayerLayer *layer = [AVPlayerLayer playerLayerWithPlayer:loop.player];
      layer.frame = rect;
      layer.videoGravity = AVLayerVideoGravityResizeAspect;
      NSView *content = [[NSView alloc] initWithFrame:rect];
      [content setWantsLayer:YES];
      [content.layer addSublayer:layer];
      [w setContentView:content];
      loop.player.muted = !sound;
      [loop.player play];
      [[NSNotificationCenter defaultCenter] addObserverForName:AVPlayerItemDidPlayToEndTimeNotification
                                                        object:item queue:[NSOperationQueue mainQueue]
                                                    usingBlock:^(NSNotification *n) {
        [loop.player seekToTime:kCMTimeZero]; [loop.player play];
      }];
      [[NSNotificationCenter defaultCenter] addObserverForName:AVPlayerItemPlaybackStalledNotification
                                                        object:item queue:[NSOperationQueue mainQueue]
                                                    usingBlock:^(NSNotification *n) {
        say(@"fs: player stalled at %.0f pos=%.2f", nowMs(), CMTimeGetSeconds([loop.player currentTime]));
      }];
    }
    [w makeKeyAndOrderFront:nil];
    [NSApp activateIgnoringOtherApps:YES];
    [loop startLink];
    say(@"fs: start clip=%s page=%s toggles=%ld period=%.0f ms sound=%d window=%.0fx%.0f",
        [clip UTF8String], page ? [page UTF8String] : "-", toggles, periodMs, sound ? 1 : 0,
        rect.size.width, rect.size.height);
    loop.toggler = [NSTimer scheduledTimerWithTimeInterval:periodMs / 1000.0 target:loop
                                                  selector:@selector(toggle:) userInfo:@(toggles) repeats:YES];
    loop.beater = [NSTimer scheduledTimerWithTimeInterval:1.0 target:loop selector:@selector(beat:)
                                                userInfo:nil repeats:YES];
    if (deadline > 0) {
      [NSTimer scheduledTimerWithTimeInterval:deadline target:loop selector:@selector(stop:)
                                     userInfo:nil repeats:NO];
    }
    if (evalJs) { [loop performSelector:@selector(evalJs) withObject:nil afterDelay:6.0]; }
    [NSApp run];
    [loop stopLink];
  }
  return 0;
}
