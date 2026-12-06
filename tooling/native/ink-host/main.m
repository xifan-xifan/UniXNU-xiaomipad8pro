#import <Cocoa/Cocoa.h>
#import <QuartzCore/QuartzCore.h>
#import <CoreImage/CoreImage.h>

/* InkHost: our own drawing on the panel, from an app LaunchServices starts.
   The wall it breaks: a binary started over ssh never reaches the screen, while `open <bundle>.app`
   does - so the layer-tree questions that need CoreAnimation rather than a browser can be asked on
   the glass. Two rows, graded by tooling/native/ink-ladder.py with --spec/--cols/--rows:
   row 0 paints the eight primitives with CoreGraphics into the window's own backing store,
   row 1 builds the same alpha questions as CoreAnimation layers, which is what WebKit hands the
   render server - and it is the arm the four invisible web probes have never been measured against.
   Cells are named in the order ink-ladder.py expects; the two corner marks locate the grid. */

static const int kCols = 8;
static const int kRows = 2;
static const CGFloat kLeft = 40, kBottom = 40, kMark = 20;

static NSRect gridRect(NSView *v) {
  NSRect b = v.bounds;
  return NSMakeRect(kLeft, kBottom, b.size.width - kLeft - (kLeft + kMark), b.size.height - kBottom - (kLeft + kMark));
}

static NSRect cellRect(NSView *v, int i) {
  NSRect g = gridRect(v);
  CGFloat gw = g.size.width / kCols, gh = g.size.height / kRows;
  int col = i % kCols, row = i / kCols;            /* row 0 is the top of the picture */
  return NSMakeRect(g.origin.x + col * gw, g.origin.y + g.size.height - (row + 1) * gh, gw, gh);
}

static NSRect probeRect(NSRect cell) {                            /* wider than the grader's 62 % window */
  CGFloat w = cell.size.width * 0.74, h = cell.size.height * 0.74;
  return NSMakeRect(cell.origin.x + (cell.size.width - w) / 2, cell.origin.y + (cell.size.height - h) / 2, w, h);
}

@interface InkView : NSView
@end

@implementation InkView

- (BOOL)isOpaque { return YES; }

- (void)drawRect:(NSRect)dirty {
  CGContextRef c = [[NSGraphicsContext currentContext] CGContext];
  CGContextSetRGBFillColor(c, 0, 0, 0, 1);
  CGContextFillRect(c, self.bounds);

  /* corner marks: red at the grid's top-left, blue at its bottom-right */
  NSRect g = gridRect(self);
  CGContextSetRGBFillColor(c, 1, 0, 0, 1);
  CGContextFillRect(c, NSMakeRect(g.origin.x, NSMaxY(g) - kMark, kMark, kMark));
  CGContextSetRGBFillColor(c, 0, 0, 1, 1);
  CGContextFillRect(c, NSMakeRect(NSMaxX(g) - kMark, g.origin.y, kMark, kMark));

  for (int i = 0; i < kCols; i++) {              /* row 0: CoreGraphics into the window surface */
    NSRect p = probeRect(cellRect(self, i));
    switch (i) {
      case 0:                                     /* plain white */
        CGContextSetRGBFillColor(c, 1, 1, 1, 1);
        CGContextFillRect(c, p);
        break;
      case 1:                                     /* fill colour at alpha .6 */
        CGContextSetRGBFillColor(c, 1, 1, 1, 0.6);
        CGContextFillRect(c, p);
        break;
      case 2:                                     /* setAlpha .6 */
        CGContextSaveGState(c); CGContextSetAlpha(c, 0.6);
        CGContextSetRGBFillColor(c, 1, 1, 1, 1); CGContextFillRect(c, p);
        CGContextRestoreGState(c);
        break;
      case 3:                                     /* transparency layer at .6 */
        CGContextSaveGState(c); CGContextBeginTransparencyLayer(c, NULL); CGContextSetAlpha(c, 0.6);
        CGContextSetRGBFillColor(c, 1, 1, 1, 1); CGContextFillRect(c, p);
        CGContextEndTransparencyLayer(c); CGContextRestoreGState(c);
        break;
      case 4: {                                   /* transparency layer with a rect */
        CGContextSaveGState(c);
        CGContextBeginTransparencyLayerWithRect(c, CGRectMake(p.origin.x, p.origin.y, p.size.width, p.size.height), NULL);
        CGContextSetRGBFillColor(c, 1, 1, 1, 1); CGContextFillRect(c, p);
        CGContextEndTransparencyLayer(c); CGContextRestoreGState(c);
        break;
      }
      case 5: {                                   /* clip to a gradient mask */
        static unsigned char m[16];
        for (int k = 0; k < 16; k++) m[k] = (unsigned char)(k * 17);
        CGColorSpaceRef cs = CGColorSpaceCreateDeviceGray();
        CGDataProviderRef dp = CGDataProviderCreateWithData(NULL, m, 16, NULL);
        CGImageRef mask = CGImageMaskCreate(4, 4, 8, 8, 4, dp, NULL, false);
        CGContextSaveGState(c);
        CGContextClipToMask(c, CGRectMake(p.origin.x, p.origin.y, p.size.width, p.size.height), mask);
        CGContextSetRGBFillColor(c, 1, 1, 1, 1); CGContextFillRect(c, p);
        CGContextRestoreGState(c);
        CGImageRelease(mask); CGDataProviderRelease(dp); CGColorSpaceRelease(cs);
        break;
      }
      case 6:                                     /* screen blend */
        CGContextSetRGBFillColor(c, 0.31, 0.31, 0.31, 1); CGContextFillRect(c, p);
        CGContextSaveGState(c); CGContextSetBlendMode(c, kCGBlendModeScreen);
        CGContextSetRGBFillColor(c, 0.6, 0.6, 0.6, 1); CGContextFillRect(c, p);
        CGContextRestoreGState(c);
        break;
      default: {                                  /* image drawn at setAlpha .6 */
        static unsigned char ib[64 * 4];
        for (int k = 0; k < 64; k++) { ib[k*4] = 255; ib[k*4+1] = 255; ib[k*4+2] = 255; ib[k*4+3] = 255; }
        CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
        CGDataProviderRef dp = CGDataProviderCreateWithData(NULL, ib, sizeof(ib), NULL);
        CGImageRef im = CGImageCreate(8, 8, 8, 32, 32, cs, kCGImageAlphaPremultipliedLast, dp, NULL,
                                      kCGRenderingIntentDefault, false);
        CGContextSaveGState(c); CGContextSetAlpha(c, 0.6);
        CGContextDrawImage(c, CGRectMake(p.origin.x, p.origin.y, p.size.width, p.size.height), im);
        CGContextRestoreGState(c);
        if (im) CGImageRelease(im); CGDataProviderRelease(dp); CGColorSpaceRelease(cs);
        break;
      }
    }
  }
}
@end

static CALayer *cellLayer(NSView *v, int i) {
  NSRect p = probeRect(cellRect(v, i));
  CALayer *l = [CALayer layer];
  l.frame = p;
  l.backgroundColor = [NSColor colorWithSRGBRed:1 green:1 blue:1 alpha:1].CGColor;
  return l;
}

int main(int argc, const char **argv) {
  @autoreleasepool {
    NSApplication *app = [NSApplication sharedApplication];
    [app setActivationPolicy:NSApplicationActivationPolicyRegular];
    NSRect f = [[NSScreen mainScreen] frame];
    NSWindow *w = [[NSWindow alloc] initWithContentRect:f
                                              styleMask:NSWindowStyleMaskBorderless
                                                backing:NSBackingStoreBuffered
                                                  defer:NO];
    InkView *v = [[InkView alloc] initWithFrame:NSMakeRect(0, 0, f.size.width, f.size.height)];
    [v setWantsLayer:YES];
    [w setContentView:v];
    [w setLevel:NSScreenSaverWindowLevel];

    CALayer *root = [v layer];
    for (int i = kCols; i < 2 * kCols; i++) {
      int s = i - kCols;
      CALayer *box = cellLayer(v, i);
      switch (s) {
        case 0: {                                            /* group alpha: parent .6 over a child */
          box.backgroundColor = [NSColor clearColor].CGColor;
          CALayer *child = [CALayer layer];
          child.frame = box.bounds;
          child.backgroundColor = [NSColor colorWithSRGBRed:1 green:1 blue:1 alpha:1].CGColor;
          [box addSublayer:child];
          box.opacity = 0.6;
          break;
        }
        case 1: {                                            /* two nested groups, .8 each: nested group
                                                                 opacity has to multiply (255 x .64 = 163) and
                                                                 stay above the grader floor, so a dropped inner
                                                                 group reads as MISSING rather than as a dim ok */
          box.backgroundColor = [NSColor clearColor].CGColor;
          box.opacity = 0.8;
          CALayer *mid = [CALayer layer];
          mid.frame = box.bounds;
          mid.opacity = 0.8;
          mid.backgroundColor = [NSColor clearColor].CGColor;
          CALayer *child = [CALayer layer];
          child.frame = box.bounds;
          child.backgroundColor = [NSColor colorWithSRGBRed:1 green:1 blue:1 alpha:1].CGColor;
          [mid addSublayer:child];
          [box addSublayer:mid];
          break;
        }
        case 2: {                                            /* a mask layer cuts the plate */
          CAShapeLayer *mask = [CAShapeLayer layer];
          mask.frame = box.bounds;
          CGMutablePathRef path = CGPathCreateMutable();
          CGPathAddRect(path, NULL, CGRectMake(0, 0, box.bounds.size.width * 0.6, box.bounds.size.height));
          mask.path = path;
          CGPathRelease(path);
          box.mask = mask;
          break;
        }
        case 3: {                                            /* blend isolation: screen inside a .6 parent */
          box.backgroundColor = [NSColor colorWithSRGBRed:0.31 green:0.31 blue:0.31 alpha:1].CGColor;
          box.opacity = 0.6;
          CALayer *child = [CALayer layer];
          child.frame = box.bounds;
          child.backgroundColor = [NSColor colorWithSRGBRed:1 green:1 blue:1 alpha:1].CGColor;
          child.compositingFilter = [CIFilter filterWithName:@"CIScreenBlendMode"];
          [box addSublayer:child];
          break;
        }
        case 4:                                              /* plain layer, control */
          break;
        case 5:                                              /* layer opacity .6, the case the web page gets right */
          box.opacity = 0.6;
          break;
        case 6: {                                            /* a shape layer draws a circle */
          box.backgroundColor = [NSColor clearColor].CGColor;
          CAShapeLayer *shape = [CAShapeLayer layer];
          shape.frame = box.bounds;
          shape.path = CGPathCreateWithEllipseInRect(box.bounds, NULL);
          [shape setValue:(id)[NSColor colorWithSRGBRed:1 green:1 blue:1 alpha:1].CGColor forKey:@"fillColor"];
          [box addSublayer:shape];
          break;
        }
        default: {                                            /* a zero-radius image filter over the plate */
          box.backgroundColor = [NSColor clearColor].CGColor;
          CALayer *child = [CALayer layer];
          child.frame = box.bounds;
          child.backgroundColor = [NSColor colorWithSRGBRed:1 green:1 blue:1 alpha:1].CGColor;
          child.filters = [NSArray arrayWithObject:[CIFilter filterWithName:@"CIGaussianBlur"]];
          [box addSublayer:child];
          break;
        }
      }
      [root addSublayer:box];
    }

    [w makeKeyAndOrderFront:nil];
    [app activateIgnoringOtherApps:YES];
    NSLog(@"InkHost: 16 cells, grid %@ marks red/blue", NSStringFromRect(gridRect(v)));
    [app run];
  }
  return 0;
}
