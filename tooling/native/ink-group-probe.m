// ink-group-probe: which CoreGraphics paths survive to the panel, measured the way the web ladder measures WebKit.
//
// The web ink ladder (tooling/native/assets/ink-ladder.html) says that in a page, element opacity below 1, mask-image and
// blend isolation reach the panel as *nothing*, while the same alpha carried in a colour or applied as a composited layer's
// own opacity reaches the panel correct. The primitives that fail are the ones that need an intermediate buffer before the
// mark can be composited. This asks the same question one level down, at CoreGraphics itself, so the answer separates
// "WebKit's tile renderer" from "the group and render-target path under CG on this GPU bridge": a black full-screen window
// with one mark per path, graded from the panel shot by tooling/native/ink-ladder.py --spec.
//
// Built on the Mac and copied over, because the tablet has no compiler:
//   scp tooling/native/ink-group-probe.m mac-lan:Codex/piano-tools/
//   ssh mac-lan 'cd ~/Codex/piano-tools && clang -O2 -o ink-group-probe ink-group-probe.m \
//     -framework Cocoa -framework QuartzCore && codesign -s - --force ink-group-probe'
// then copy it to /usr/local/bin on the tablet and keep it on screen while the panel is shot:
//   launchctl asuser 501 /usr/local/bin/ink-group-probe 10 &
//
// It shows a window and quits by itself; it writes no files and changes no settings.
#import <Cocoa/Cocoa.h>
#import <QuartzCore/QuartzCore.h>
#include <dlfcn.h>

/* The group API CoreGraphics uses for a transparency layer is not in the public headers, so it is resolved at run time.
   Whether the symbol is even present on this system is itself an answer, and it is printed rather than assumed. */
typedef void (*PushGroupFn)(CGContextRef);
typedef void (*PopGroupFn)(CGContextRef);

#define NCELL 8
#define NCOLS 4
#define NROWS 2
static const char *NAMES[NCELL] = {
    "baseline white", "CG group alpha .6", "CG setAlpha .6", "CG colour alpha .6",
    "buffer image a1", "buffer image a.6", "NSImage fraction .6", "CALayer opacity .6" };

static void cellRect(int i, CGFloat W, CGFloat H, CGFloat *x, CGFloat *y, CGFloat *cw, CGFloat *ch) {
    *cw = W / NCOLS; *ch = H / NROWS;
    *x = (i % NCOLS) * (*cw);
    *y = H - ((i / NCOLS) + 1) * (*ch);       /* CG and CALayer share this bottom-left space in a non-flipped view */
}

static CGImageRef bufferImage(CGFloat side) {
    CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
    CGContextRef b = CGBitmapContextCreate(NULL, (size_t)side, (size_t)side, 8, 0, cs,
                                           (CGBitmapInfo) kCGImageAlphaPremultipliedLast);
    CGColorSpaceRelease(cs);
    if (!b) return NULL;
    CGContextSetRGBFillColor(b, 1, 1, 1, 1);
    CGContextFillRect(b, CGRectMake(0, 0, side, side));
    CGImageRef img = CGBitmapContextCreateImage(b);
    CGContextRelease(b);
    return img;
}

@interface ProbeView : NSView
@end

@implementation ProbeView
- (BOOL)isOpaque { return YES; }
- (void)drawRect:(NSRect)dirty {
    CGContextRef c = [[NSGraphicsContext currentContext] CGContext];
    CGFloat W = self.bounds.size.width, H = self.bounds.size.height;
    CGContextSetRGBFillColor(c, 0, 0, 0, 1);
    CGContextFillRect(c, self.bounds);
    /* two solid corner marks, so the grader finds the grid inside the shot instead of trusting a coordinate */
    CGContextSetRGBFillColor(c, 1, 0, 0, 1); CGContextFillRect(c, CGRectMake(0, H - 24, 24, 24));
    CGContextSetRGBFillColor(c, 0, 0, 1, 1); CGContextFillRect(c, CGRectMake(W - 24, 0, 24, 24));
    CGFloat x, y, cw, ch;
    for (int i = 0; i < NCELL; i++) {
        cellRect(i, W, H, &x, &y, &cw, &ch);
        CGFloat side = 64;
        CGRect mark = CGRectMake(x + (cw - side) / 2, y + (ch - side) / 2, side, side);
        if (i == NCELL - 1) continue;                       /* the CALayer arm is a sublayer, not a fill */
        CGContextSaveGState(c);
        switch (i) {
            case 0:
                CGContextSetRGBFillColor(c, 1, 1, 1, 1);
                CGContextFillRect(c, mark); break;
            case 1: {
                PushGroupFn push = (PushGroupFn) dlsym(RTLD_DEFAULT, "CGContextPushGroup");
                PopGroupFn pop = (PopGroupFn) dlsym(RTLD_DEFAULT, "CGContextPopGroup");
                if (!push || !pop) {
                    fprintf(stderr, "cell 2: CoreGraphics has no group API here (push=%p pop=%p), black is the tool, not the panel\n",
                            (void *) push, (void *) pop);
                    break;
                }
                push(c); CGContextSetAlpha(c, 0.6);
                CGContextSetRGBFillColor(c, 1, 1, 1, 1); CGContextFillRect(c, mark);
                pop(c); break;
            }
            case 2:
                CGContextSetAlpha(c, 0.6);
                CGContextSetRGBFillColor(c, 1, 1, 1, 1); CGContextFillRect(c, mark); break;
            case 3:
                CGContextSetRGBFillColor(c, 1, 1, 1, 0.6);
                CGContextFillRect(c, mark); break;
            case 4: case 5: {
                CGImageRef img = bufferImage(side);
                if (img) {
                    if (i == 5) CGContextSetAlpha(c, 0.6);
                    CGContextDrawImage(c, mark, img);
                    CGImageRelease(img);
                } else fprintf(stderr, "cell %d: no bitmap context could be made\n", i + 1);
                break;
            }
            case 6: {
                CGImageRef img = bufferImage(side);
                if (img) {
                    NSImage *ni = [[NSImage alloc] initWithCGImage:img size:NSMakeSize(side, side)];
                    [ni drawInRect:mark fromRect:NSZeroRect operation:NSCompositingOperationSourceOver fraction:0.6];
                    CGImageRelease(img);
                } else fprintf(stderr, "cell 7: no bitmap context could be made\n");
                break;
            }
        }
        CGContextRestoreGState(c);
    }
    NSDictionary *attrs = @{ NSFontAttributeName: [NSFont systemFontOfSize:13],
                             NSForegroundColorAttributeName: [NSColor colorWithWhite:0.42 alpha:1] };
    for (int i = 0; i < NCELL; i++) {
        cellRect(i, W, H, &x, &y, &cw, &ch);
        NSString *s = [NSString stringWithFormat:@"%d %s", i + 1, NAMES[i]];
        [s drawAtPoint:NSMakePoint(x + 8, H - (y + ch) + 6) withAttributes:attrs];
    }
}
@end

int main(int argc, const char **argv) {
    @autoreleasepool {
        NSTimeInterval secs = (argc > 1) ? atof(argv[1]) : 8;
        if (secs < 2) secs = 2;
        [NSApplication sharedApplication];
        /* launched from a shell this process is not a registered foreground app, and a prohibited app's windows are never drawn */
        [NSApp setActivationPolicy:NSApplicationActivationPolicyRegular];
        NSWindow *w = [[NSWindow alloc] initWithContentRect:[NSScreen mainScreen].frame
                                                  styleMask:NSWindowStyleMaskBorderless backing:NSBackingStoreBuffered
                                                    defer:NO];
        [w setBackgroundColor:[NSColor blackColor]];
        ProbeView *v = [[ProbeView alloc] initWithFrame:w.contentLayoutRect];
        v.wantsLayer = YES;
        [w setContentView:v];
        /* cell 8: the compositor's own opacity, which the web ladder reports as applied correctly */
        CGFloat x, y, cw, ch;
        cellRect(NCELL - 1, v.bounds.size.width, v.bounds.size.height, &x, &y, &cw, &ch);
        CALayer *mark = [CALayer layer];
        mark.frame = CGRectMake(x + (cw - 64) / 2, y + (ch - 64) / 2, 64, 64);
        mark.backgroundColor = [NSColor colorWithWhite:1 alpha:1].CGColor;
        mark.opacity = 0.6;
        [v.layer addSublayer:mark];
        [w makeKeyAndOrderFront:nil];
        [NSApp activateIgnoringOtherApps:YES];
        [w orderFrontRegardless];
        /* the window only reaches the screen through the run loop, so this runs the app instead of sleeping on the main thread */
        fprintf(stderr, "ink-group-probe: on screen for %.0f s\n", secs);
        [NSTimer scheduledTimerWithTimeInterval:secs repeats:NO block:^(NSTimer *t) {
            fprintf(stderr, "ink-group-probe: done\n");
            [NSApp terminate:nil];
        }];
        [NSApp run];
    }
    return 0;
}
