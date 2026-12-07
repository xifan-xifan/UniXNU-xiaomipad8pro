// SPDX-License-Identifier: BSD-2-Clause-Patent
// piano-play-check: continuous application playback with the frame counts Apple keeps.
//
//   piano-play-check FILE [SECONDS] [LOOP]
//
// Plays FILE in an on-screen window through AVPlayer, so VideoToolbox chooses the decoder and
// WindowServer presents the frames, for SECONDS (default 30). LOOP=1 (default) restarts the item at
// each end, which is how a short fixture becomes a continuous stream. At the end it prints one line
// with the AVPlayerItemAccessLog counters: frames decoded, frames dropped, corrected frames, stalls,
// the played duration and whether the item reached its end.
//
// Run it as the console user: an ssh root session has no screen for the layer to present to.
// Read-only apart from its own process.
#import <AppKit/AppKit.h>
#import <AVFoundation/AVFoundation.h>
#import <CoreMedia/CoreMedia.h>
#include <stdio.h>
#include <stdlib.h>

static void fourcc(OSType code, char out[5])
{
  for (int i = 0; i < 4; i++) { out[i] = (char)((code >> (24 - 8 * i)) & 0xff); }
  out[4] = 0;
}

// The access-log event class changes shape between releases (macOS 27 declares it without the
// frame-count properties older SDKs exposed), so read whatever it actually carries through the
// runtime instead of trusting the headers. Every numeric property whose name mentions a frame
// count, a drop, a decode, a correction or a stall is summed over the events and reported.
#import <objc/runtime.h>
#include <ctype.h>
#include <string.h>

static BOOL interesting(NSString *name)
{
  static const char *needles[] = {"rame", "tall", "ropped", "ecoded", "orrection", "layed", "nerrun"};
  for (unsigned i = 0; i < sizeof needles / sizeof *needles; i++) {
    if ([name rangeOfString:[NSString stringWithUTF8String:needles[i]]].location != NSNotFound) { return YES; }
  }
  return NO;
}

static void report(NSString *path, NSTimeInterval seconds, unsigned restarts, AVPlayerItemAccessLog *log,
                   BOOL ended, unsigned samples, double shortfalls, unsigned notReady)
{
  NSArray *events = log.events;
  printf("piano-play-check: events=%lu\n", (unsigned long)events.count);
  NSMutableDictionary<NSString *, NSNumber *> *sums = [NSMutableDictionary dictionary];
  for (NSUInteger e = 0; e < events.count; e++) {
    id ev = events[e];
    unsigned int count = 0;
    objc_property_t *props = class_copyPropertyList([ev class], &count);
    for (unsigned int i = 0; i < count; i++) {
      NSString *name = [NSString stringWithUTF8String:property_getName(props[i])];
      if (!interesting(name)) { continue; }
      id value = [ev valueForKey:name];
      if (![value isKindOfClass:[NSNumber class]]) { continue; }
      const double v = [value doubleValue];
      sums[name] = @(sums[name].doubleValue + v);
      if (e == 0) { printf("piano-play-check: event0 %s=%.2f\n", name.UTF8String, v); }
    }
    free(props);
  }
  NSMutableString *line = [NSMutableString stringWithString:@"piano-play-check: RESULT"];
  [line appendFormat:@" file=%@", path];
  [line appendFormat:@" seconds=%.1f restarts=%u end=%d samples=%u late=%.2f not-ready=%u", seconds, restarts,
                    ended ? 1 : 0, samples, shortfalls, notReady];
  for (NSString *name in [sums.allKeys sortedArrayUsingSelector:@selector(compare:)]) {
    [line appendFormat:@" %@=%.0f", name, sums[name].doubleValue];
  }
  printf("%s\n", line.UTF8String);
}

int main(int argc, const char *argv[])
{
  @autoreleasepool {
    if (argc < 2) { fprintf(stderr, "usage: piano-play-check FILE [SECONDS] [LOOP]\n"); return 2; }
    NSString *path = [NSString stringWithUTF8String:argv[1]];
    const NSTimeInterval seconds = argc > 2 ? atof(argv[2]) : 30.0;
    const BOOL looping = argc > 3 ? atoi(argv[3]) != 0 : YES;
    NSURL *url = [NSURL fileURLWithPath:path];
    AVURLAsset *asset = [AVURLAsset URLAssetWithURL:url options:nil];
    AVAssetTrack *track = [[asset tracksWithMediaType:AVMediaTypeVideo] firstObject];
    if (!track) { fprintf(stderr, "piano-play-check: no video track in %s\n", argv[1]); return 2; }
    char sub[5] = "????";
    CMFormatDescriptionRef fd = (__bridge CMFormatDescriptionRef)[track.formatDescriptions firstObject];
    if (fd) { fourcc(CMFormatDescriptionGetMediaSubType(fd), sub); }
    const CMVideoDimensions dims = CMVideoFormatDescriptionGetDimensions(fd);
    printf("piano-play-check: track fourcc=%s %dx%d %.3f fps duration=%.2f\n", sub, dims.width, dims.height,
           track.nominalFrameRate, CMTimeGetSeconds(asset.duration));

    NSWindow *window = [[NSWindow alloc]
        initWithContentRect:NSMakeRect(0, 0, 1280, 720)
                  styleMask:(NSWindowStyleMaskTitled | NSWindowStyleMaskClosable)
                    backing:NSBackingStoreBuffered
                      defer:NO];
    [window setTitle:@"piano-play-check"];
    AVPlayer *player = [AVPlayer playerWithPlayerItem:[AVPlayerItem playerItemWithAsset:asset]];
    AVPlayerItem *item = player.currentItem;
    item.preferredForwardBufferDuration = 2.0;
    // macOS 27 declares neither AVPlayerItemAccessLog.enabled nor the event's counters, but the
    // objects still answer to them, so turn logging on through the runtime.
    @try { [item.accessLog setValue:@YES forKey:@"enabled"]; }
    @catch (NSException *e) { printf("piano-play-check: access log could not be enabled: %s\n", e.reason.UTF8String); }
    AVPlayerLayer *layer = [AVPlayerLayer playerLayerWithPlayer:player];
    layer.frame = window.contentView.bounds;
    layer.videoGravity = AVLayerVideoGravityResizeAspect;
    [window.contentView.layer addSublayer:layer];
    [window makeKeyAndOrderFront:nil];
    [NSApp activateIgnoringOtherApps:YES];

    __block BOOL ended = NO;
    __block unsigned restarts = 0;
    id note = [[NSNotificationCenter defaultCenter]
        addObserverForName:AVPlayerItemDidPlayToEndTimeNotification
                    object:item
                       queue:[NSOperationQueue mainQueue]
                  usingBlock:^(NSNotification *note) {
                    (void)note;
                    ended = YES;
                    if (looping) {
                      restarts++;
                      [item seekToTime:kCMTimeZero completionHandler:^(BOOL finished) { (void)finished; }];
                      [player play];
                    }
                  }];

    const NSTimeInterval start = [NSDate timeIntervalSinceReferenceDate];
    [player play];
    // Watch the playhead once a second: a stream that advances by about the wall-clock step is
    // presenting in real time, and every shortfall is a visible stall. Ready-for-display says
    // whether WindowServer had a frame to show at the sample.
    NSTimeInterval lastSample = start, lastPosition = 0.0;
    double shortfalls = 0.0; unsigned samples = 0, notReady = 0;
    while ([NSDate timeIntervalSinceReferenceDate] - start < seconds) {
      const NSTimeInterval now = [NSDate timeIntervalSinceReferenceDate];
      if (now - lastSample >= 1.0) {
        const double pos = CMTimeGetSeconds(item.currentTime);
        const double advanced = pos - lastPosition;
        const double wall = now - lastSample;
        if (pos > lastPosition) { samples++; if (advanced < wall * 0.9) { shortfalls += wall - advanced; } }
        if (!layer.isReadyForDisplay) { notReady++; }
        lastPosition = pos; lastSample = now;
      }
      NSEvent *event;
      while ((event = [NSApp nextEventMatchingMask:NSEventMaskAny
                                         untilDate:[NSDate dateWithTimeIntervalSinceNow:0.05]
                                            inMode:NSDefaultRunLoopMode
                                           dequeue:YES]) != nil) {
        [NSApp sendEvent:event];
      }
    }
    [player pause];
    report(path, [NSDate timeIntervalSinceReferenceDate] - start, restarts, item.accessLog, ended, samples, shortfalls,
           notReady);
    [[NSNotificationCenter defaultCenter] removeObserver:note];
  }
  return 0;
}
