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
//   fs: transition enter 412 ms frames 49 of 50    the ask-to-notification span and the frames the panel actually got
//   fs: profile <kind> 100ms 12 12 3 0 0 7 12 ...   every 100 ms after a mark: the shape of one animation, so "choppy"
//                                       is a run of buckets below the 12 a 120 Hz panel owes, not an impression
//   fs: eval at <ms> -> <page says>     whatever -E returns, e.g. the computed style of the page's own control icons
//   fs: page fullscreen at <ms> ...     -F: the page's own fullscreen state as it changes, which is the only transition
//                                       mark bilibili has - element fullscreen never tells AppKit anything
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
static _Atomic long dlFrames = 0;      // what beat: reports, and clears
static _Atomic long dlTotal = 0;       // never cleared: the only thing a mark or a bucket may be measured against

static double nowMs(void) {
  return ([[NSDate date] timeIntervalSince1970] - startedAt) * 1000.0;
}

static double epochMs(void) { return [[NSDate date] timeIntervalSince1970] * 1000.0; }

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
  atomic_fetch_add(&dlTotal, 1);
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
@property bool elementHold;      // -C with -H: the page took fullscreen itself, so it is the page that has to leave it
@property bool profileOn;        // -P: sample the display link every 100 ms after each mark
@property(strong) NSTimer *profiler;
@property(strong) NSMutableArray *profile;
@property long profileBaseline, profileBuckets;
@property double markMs;         // the ask; the pair below it turns the animation into frames-per-second and duration
@property long markFrames;
@property(copy) NSString *markKind;
@property(strong) NSArray *evalTasks;
@property(strong) NSMutableArray *evalTimers;   // holding them keeps the one-shot evals alive until they fire   // -E js with its -T delay, in the order given
@property bool pollFull;                // -F: watch the page's own fullscreen element
@property(strong) NSTimer *fullPoll;
@property(copy) NSString *fullState;
@end

@implementation FsLoop
- (void)windowDidEnterFullScreen:(NSNotification *)n {
  self.full = true; self.entered++;
  NSRect f = self.window.frame;
  say(@"fs: entered fullscreen at %.0f %.0fx%.0f", nowMs(), f.size.width, f.size.height);
  [self closeMark];
}
- (void)windowDidExitFullScreen:(NSNotification *)n {
  self.full = false; self.exited++;
  NSRect f = self.window.frame;
  say(@"fs: exited fullscreen at %.0f %.0fx%.0f", nowMs(), f.size.width, f.size.height);
  [self closeMark];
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
  say(@"fs: click issued at %.0f epoch=%.0f fx=%.2f fy=%.2f point=%.0f,%.0f view=%.0fx%.0f", nowMs(), epochMs(), self.clickFx, self.clickFy,
      loc.x, loc.y, b.size.width, b.size.height);
  [self openMark:@"click"];
  if (self.profileOn) [self startProfile:@"click"];
}
// Where the web view really is, in the units a panel shot uses. A CSS rect read out of the page is only usable once the
// window's own screen rect, its backing scale and the main screen's height in device pixels are known too, and the
// fullscreen transition changes all three, so this is printed next to every eval rather than once at start-up.
- (void)printViewFrame {
  if (!self.web) { say(@"fs: view frame at %.0f skipped: no web view", nowMs()); return; }
  NSWindow *win = self.web.window;
  if (!win) { say(@"fs: view frame at %.0f skipped: web view has no window", nowMs()); return; }
  NSRect scr = [win convertRectToScreen:self.web.frame];
  NSScreen *main = [NSScreen screens].firstObject;
  NSRect mainBack = main ? [main convertRectToBacking:main.frame] : NSMakeRect(0, 0, 1, 1);
  NSRect back = [win convertRectToBacking:scr];
  CGFloat top = NSMaxY(mainBack) - NSMaxY(back);   // a panel shot is measured from the top edge
  say(@"fs: view backing x=%.0f y=%.0f w=%.0f h=%.0f top=%.0f scale=%.2f screen=%.0fx%.0f at %.0f",
      back.origin.x, back.origin.y, back.size.width, back.size.height, top, win.backingScaleFactor,
      mainBack.size.width, mainBack.size.height, nowMs());
}

- (void)evalJs {
  if (!self.web || !self.evalJs.length) return;
  [self printViewFrame];
  [self.web evaluateJavaScript:self.evalJs completionHandler:^(id result, NSError *error) {
    say(@"fs: eval at %.0f -> %@%@", nowMs(), result ? result : @"(nil)",
        error ? [NSString stringWithFormat:@" error=%@", error.localizedDescription] : @"");
  }];
}
- (void)toggle:(NSTimer *)t {
  if (self.clickFx >= 0) {
    // -C with -H: the click is the page's own fullscreen button, so one is enough and the round then runs *inside*
    // element fullscreen - which is where bilibili draws the bar the owner says is invisible.
    if (self.hold) { [self.toggler invalidate]; self.toggler = nil; self.elementHold = true; }
    [self clickWeb];
    return;
  }
  if (self.hold) {
    // -H: enter fullscreen once and stay there. The round that asks whether the page keeps its own bars over the clip
    // in fullscreen has to survive the transition it just made, so the timer retires itself instead of counting down.
    [self.toggler invalidate]; self.toggler = nil;
    self.issued++;
    say(@"fs: hold %ld: entering fullscreen at %.0f and staying", self.issued, nowMs());
    [self openMark:@"enter"];
    if (self.profileOn) [self startProfile:@"enter"];
    [self.window toggleFullScreen:nil];
    return;
  }
  if (self.issued >= (long)[[t userInfo] integerValue]) { [self stop:nil]; return; }
  self.issued++;
  say(@"fs: toggle %ld issued at %.0f%s", self.issued, nowMs(), self.full ? @" (leaving)" : @" (entering)");
  [self openMark:(self.full ? @"exit" : @"enter")];
  if (self.profileOn) [self startProfile:(self.full ? @"exit" : @"enter")];
  [self.window toggleFullScreen:nil];
}
// A mark opens when this process asks for the transition and closes when AppKit says it happened. What the panel really
// presented in between is the only honest measure of a "choppy" animation: at 120 Hz a 400 ms transition owes about 48
// frames, and a compositor that stalls mid-animation shows it as a duration that grew while the frame count did not.
- (void)openMark:(NSString *)kind {
  self.markMs = nowMs();
  self.markFrames = atomic_load(&dlTotal);
  self.markKind = kind;
}
- (void)closeMark {
  if (!self.markMs) return;
  double dur = nowMs() - self.markMs;
  long frames = atomic_load(&dlTotal) - self.markFrames;
  long owed = (long)(dur / 1000.0 * 120.0 + 0.5);
  say(@"fs: transition %@ %.0f ms frames %ld of %ld", self.markKind, dur, frames, owed);
  self.markMs = 0.0;
}
// The finer shape, because a duration alone cannot tell a slow animation from one that stops dead for 200 ms and then
// finishes. Twenty buckets of the panel's own cadence, starting at the mark, printed as one line.
- (void)startProfile:(NSString *)kind {
  [self.profiler invalidate];
  self.profile = [NSMutableArray array];
  self.profileBaseline = atomic_load(&dlTotal);
  self.profileBuckets = 0;
  self.markKind = kind;
  self.profiler = [NSTimer scheduledTimerWithTimeInterval:0.1 target:self selector:@selector(profileTick:) userInfo:nil repeats:YES];
}
- (void)profileTick:(NSTimer *)t {
  long now = atomic_load(&dlTotal);
  [self.profile addObject:@(now - self.profileBaseline)];
  self.profileBaseline = now;
  if (++self.profileBuckets < 20) return;
  [self.profiler invalidate]; self.profiler = nil;
  // The median is this machine's own cadence (60 Hz here, 120 Hz on the tablet), so the buckets are graded against it and
  // not against a number guessed from a datasheet. A stall is a run of buckets far below that.
  NSArray *sorted = [self.profile sortedArrayUsingSelector:@selector(compare:)];
  long med = [(NSNumber *)sorted[sorted.count / 2] integerValue];
  NSMutableString *row = [NSMutableString string];
  long least = 1 << 30;
  for (NSNumber *n in self.profile) { [row appendFormat:@" %ld", (long)n.integerValue]; if (n.integerValue < least) least = n.integerValue; }
  say(@"fs: profile %@ 100ms min %ld med %ld:%@", self.markKind, least, med, row);
}
// Element fullscreen is invisible to AppKit: no window notification, no Space, no didEnterFullScreen. The page knows, so
// the page is asked - and the answer, timestamped against the click that caused it, is what makes the transition measurable.
- (void)pollFullTick:(NSTimer *)t {
  if (!self.web) return;
  [self.web evaluateJavaScript:@"(function(){var e=document.fullscreenElement||document.webkitFullscreenElement;if(!e)return '';var r=e.getBoundingClientRect();return e.tagName+' '+Math.round(r.width)+'x'+Math.round(r.height)})()"
             completionHandler:^(id result, NSError *error) {
    NSString *now = [result isKindOfClass:[NSString class]] ? result : @"";
    if ([now isEqualToString:(self.fullState ?: @"")]) return;
    self.fullState = now;
    say(@"fs: page fullscreen at %.0f %@", nowMs(), now.length ? now : @"(none)");
  }];
}
- (void)evalTask:(id)obj {
  // Called from the one-shot timer, whose argument is the timer itself; the dictionary rides along as its userInfo.
  NSDictionary *task = [obj isKindOfClass:[NSDictionary class]] ? obj : ((NSTimer *)obj).userInfo;
  NSString *js = task[@"js"];
  if (!self.web || !js.length) {
    say(@"fs: eval at %.0f skipped: web=%@ js=%ld characters", nowMs(), self.web ? @"present" : @"nil", (long)js.length);
    return;
  }
  [self printViewFrame];
  [self.web evaluateJavaScript:js completionHandler:^(id result, NSError *error) {
    say(@"fs: eval at %.0f -> %@%@", nowMs(), result ? result : @"(nil)",
        error ? [NSString stringWithFormat:@" error=%@", error.localizedDescription] : @"");
  }];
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
  [self.profiler invalidate]; self.profiler = nil;
  if (self.elementHold) {
    // The page took the Space, so only the page can give it back; leaving it fullscreen hands the next leg a fullscreen
    // web view where it expects a desktop.
    self.elementHold = false;
    say(@"fs: leaving the page's own fullscreen before the window closes at %.0f", nowMs());
    if (self.web) [self.web evaluateJavaScript:@"(document.exitFullscreen && document.exitFullscreen(), 1)" completionHandler:nil];
    [NSTimer scheduledTimerWithTimeInterval:1.5 target:self selector:@selector(stop:) userInfo:nil repeats:NO];
    return;
  }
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
    bool profileOn = false;
    bool pollFull = false;
    double evalDelay = 6.0;
    NSMutableArray *evals = [NSMutableArray array];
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
      else if (!strcmp(argv[i], "-P")) profileOn = true;
      else if (!strcmp(argv[i], "-F")) pollFull = true;
      else if (!strcmp(argv[i], "-T") && i + 1 < argc) evalDelay = atof(argv[++i]);
      else if (!strcmp(argv[i], "-E") && i + 1 < argc) {
        // @path takes the JavaScript from a file: the legs that start this tool run it through ssh and a nested `sh -c`, where a
        // multi-line script inside "..." loses its quotes on the way and the graded pass came back without a single view line.
        const char *given = argv[++i];
        if (given[0] == '@') {
          NSString *path = [NSString stringWithUTF8String:given + 1];
          NSData *raw = [NSData dataWithContentsOfFile:path];
          if (!raw) { printf("-E @%s: cannot read that file\n", given + 1); return 2; }
          evalJs = [[NSString alloc] initWithData:raw encoding:NSUTF8StringEncoding];
          if (!evalJs.length) { printf("-E @%s: empty or not UTF-8\n", given + 1); return 2; }
        } else {
          evalJs = [NSString stringWithUTF8String:given];
        }
        [evals addObject:@{@"js": evalJs, @"delay": @(evalDelay)}];
      }
      else { printf("usage: piano-fs-loop [-f clip] [-w page-url] [-n toggles] [-p period-ms] [-o log] [-d seconds] [-H] [-P] [-F] [-C fx,fy] [-T secs] [-E js|@file] [-s]\n"); return 2; }
    }
    @autoreleasepool {
      [NSApplication sharedApplication];
      [NSApp setActivationPolicy:NSApplicationActivationPolicyRegular];
    }
    FsLoop *loop = [FsLoop new];
    loop.hold = hold; loop.clickFx = clickFx; loop.clickFy = clickFy; loop.evalJs = evalJs;
    loop.profileOn = profileOn; loop.evalTasks = evals; loop.pollFull = pollFull;
    NSRect rect = NSMakeRect(200, 160, 1100, 700);
    NSWindow *w = [[NSWindow alloc] initWithContentRect:rect
                                              styleMask:(NSWindowStyleMaskTitled | NSWindowStyleMaskClosable |
                                                         NSWindowStyleMaskResizable | NSWindowStyleMaskMiniaturizable)
                                                backing:NSBackingStoreBuffered defer:NO];
    [w setTitle:@"piano-fs-loop"];
    [w setDelegate:loop];
    loop.window = w;
    if (page) {
      if (pollFull) {
        loop.fullPoll = [NSTimer scheduledTimerWithTimeInterval:0.25 target:loop selector:@selector(pollFullTick:)
                                                       userInfo:nil repeats:YES];
      }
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
    say(@"fs: start epoch=%.0f clip=%s page=%s toggles=%ld period=%.0f ms sound=%d window=%.0fx%.0f",
        epochMs(), [clip UTF8String], page ? [page UTF8String] : "-", toggles, periodMs, sound ? 1 : 0,
        rect.size.width, rect.size.height);
    loop.toggler = [NSTimer scheduledTimerWithTimeInterval:periodMs / 1000.0 target:loop
                                                  selector:@selector(toggle:) userInfo:@(toggles) repeats:YES];
    loop.beater = [NSTimer scheduledTimerWithTimeInterval:1.0 target:loop selector:@selector(beat:)
                                                userInfo:nil repeats:YES];
    if (deadline > 0) {
      [NSTimer scheduledTimerWithTimeInterval:deadline target:loop selector:@selector(stop:)
                                     userInfo:nil repeats:NO];
    }
    // Scheduled the same way as every other timer in this process, and counted out loud. performSelector:withObject:afterDelay:
    // was the earlier form, and on the board it silently never fired: the whole window from exec to the first beat belongs to
    // AppKit waiting on the session, and a -E leg that reaches the graded pass without a `fs: eval` line has nothing to show for
    // itself, which is how control-on-panel-check graded a page it had actually read (ul240, 2026-12-12 05:08 and again 05:15).
    loop.evalTimers = [NSMutableArray array];
    for (NSDictionary *task in evals) {
      double delay = [task[@"delay"] doubleValue];
      [loop.evalTimers addObject:[NSTimer scheduledTimerWithTimeInterval:delay target:loop
                                                                selector:@selector(evalTask:) userInfo:task repeats:NO]];
    }
    say(@"fs: %ld eval task(s) scheduled at +%ld s", (long)evals.count, (long)(evals.count ? [evals[0][@"delay"] doubleValue] : 0));
    [NSApp run];
    [loop stopLink];
  }
  return 0;
}
