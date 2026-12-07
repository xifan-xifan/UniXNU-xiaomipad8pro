// SPDX-License-Identifier: BSD-2-Clause-Patent
// piano-make-clip: write a plain H.264 clip for the playback checks, with nothing but AVFoundation.
//
//   piano-make-clip OUT [WIDTH] [HEIGHT] [FPS] [SECONDS]
//
// The frames carry a scrolling bar, a column grid that shifts every frame and a block counter that
// reads the frame number in binary, so a stalled or repeated frame is visible in a screenshot and in
// a hash. Built on the build host; the clip is what the tablet plays.
#import <AVFoundation/AVFoundation.h>
#import <CoreGraphics/CoreGraphics.h>
#import <CoreVideo/CoreVideo.h>
#include <stdio.h>
#include <stdlib.h>


int main(int argc, const char *argv[])
{
  @autoreleasepool {
    if (argc < 2) { fprintf(stderr, "usage: piano-make-clip OUT [WIDTH] [HEIGHT] [FPS] [SECONDS]\n"); return 2; }
    const int width = argc > 2 ? atoi(argv[2]) : 1920;
    const int height = argc > 3 ? atoi(argv[3]) : 1080;
    const double fps = argc > 4 ? atof(argv[4]) : 30.0;
    const double seconds = argc > 5 ? atof(argv[5]) : 30.0;
    const long frames = (long)(fps * seconds);

    NSURL *out = [NSURL fileURLWithPath:[NSString stringWithUTF8String:argv[1]]];
    [[NSFileManager defaultManager] removeItemAtURL:out error:nil];
    NSError *error = nil;
    AVAssetWriter *writer = [AVAssetWriter assetWriterWithURL:out fileType:AVFileTypeQuickTimeMovie error:&error];
    AVAssetWriterInput *input = [AVAssetWriterInput assetWriterInputWithMediaType:AVMediaTypeVideo
                                                                   outputSettings:@{AVVideoCodecKey: AVVideoCodecTypeH264,
                                                                                     AVVideoWidthKey: @(width),
                                                                                     AVVideoHeightKey: @(height)}];
    [input setExpectsMediaDataInRealTime:NO];
    NSDictionary *attrs = @{(NSString *)kCVPixelBufferPixelFormatTypeKey: @(kCVPixelFormatType_32BGRA),
                            (NSString *)kCVPixelBufferWidthKey: @(width),
                            (NSString *)kCVPixelBufferHeightKey: @(height)};
    AVAssetWriterInputPixelBufferAdaptor *adaptor =
        [AVAssetWriterInputPixelBufferAdaptor assetWriterInputPixelBufferAdaptorWithAssetWriterInput:input
                                                        sourcePixelBufferAttributes:attrs];
    if (![writer canAddInput:input]) { fprintf(stderr, "piano-make-clip: input refused\n"); return 2; }
    [writer addInput:input];
    if (![writer startWriting]) { fprintf(stderr, "piano-make-clip: startWriting failed\n"); return 2; }
    [writer startSessionAtSourceTime:kCMTimeZero];

    CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
    long written = 0;
    while (written < frames) {
      // The adaptor has no readiness property of its own on macOS 27; the input it feeds does.
      if (![input isReadyForMoreMediaData]) { [NSThread sleepForTimeInterval:0.01]; continue; }
      CVPixelBufferRef pb = NULL;
      if (CVPixelBufferCreate(kCFAllocatorDefault, width, height, kCVPixelFormatType_32BGRA, NULL, &pb) != kCVReturnSuccess) {
        fprintf(stderr, "piano-make-clip: pixel buffer failed at %ld\n", written); break;
      }
      CVPixelBufferLockBaseAddress(pb, 0);
      CGContextRef ctx = CGBitmapContextCreate(CVPixelBufferGetBaseAddress(pb), width, height, 8,
                                               CVPixelBufferGetBytesPerRow(pb), space,
                                               kCGImageAlphaPremultipliedFirst | kCGBitmapByteOrder32Little);
      const double f = (double)written;
      CGContextSetRGBFillColor(ctx, 0.06, 0.08, 0.12, 1);
      CGContextFillRect(ctx, CGRectMake(0, 0, width, height));
      // scrolling bar: one full sweep across the clip
      const double sweep = f / (double)frames;
      CGContextSetRGBFillColor(ctx, 0.95, 0.75, 0.20, 1);
      CGContextFillRect(ctx, CGRectMake(sweep * (width - 160), height * 0.45, 160, 80));
      // a column grid that shifts by 8 pixels every frame, so a repeated frame is obvious
      CGContextSetRGBFillColor(ctx, 0.25, 0.55, 0.85, 1);
      for (int x = -(int)(f * 8.0) % 96; x < width; x += 96) {
        CGContextFillRect(ctx, CGRectMake(x, 0, 3, height));
      }
      // the frame number in binary, twelve bits, bottom left
      for (int bit = 0; bit < 12; bit++) {
        const BOOL on = ((written >> bit) & 1) != 0;
        CGContextSetRGBFillColor(ctx, on ? 1.0 : 0.18, on ? 1.0 : 0.18, on ? 1.0 : 0.18, 1);
        CGContextFillRect(ctx, CGRectMake(40 + bit * 46, 40, 36, 36));
      }
      CGContextRelease(ctx);
      CVPixelBufferUnlockBaseAddress(pb, 0);
      const CMTime pts = CMTimeMake(written, (int32_t)fps);   // exact frames/timescale, no rounding
      if (![adaptor appendPixelBuffer:pb withPresentationTime:pts]) {
        fprintf(stderr, "piano-make-clip: append failed at %ld: %s %ld %s\n", written, writer.error.domain.UTF8String,
                (long)writer.error.code, writer.error.localizedDescription.UTF8String);
        CVPixelBufferRelease(pb);
        return 2;
      }
      CVPixelBufferRelease(pb);
      written++;
    }
    CGColorSpaceRelease(space);
    [input markAsFinished];
    [writer endSessionAtSourceTime:CMTimeMakeWithSeconds((double)written / fps, (int32_t)fps)];
    if (writer.status == AVAssetWriterStatusFailed) {
      fprintf(stderr, "piano-make-clip: %s\n", writer.error.localizedDescription.UTF8String); return 2;
    }
    dispatch_semaphore_t done = dispatch_semaphore_create(0);
    [writer finishWritingWithCompletionHandler:^{ dispatch_semaphore_signal(done); }];
    dispatch_semaphore_wait(done, DISPATCH_TIME_FOREVER);
    printf("piano-make-clip: wrote %ld frames %dx%d@%.0f to %s (%lld bytes)\n", written, width, height, fps,
           argv[1], (long long)[[[NSFileManager defaultManager] attributesOfItemAtPath:[NSString stringWithUTF8String:argv[1]] error:nil] fileSize]);
  }
  return 0;
}
