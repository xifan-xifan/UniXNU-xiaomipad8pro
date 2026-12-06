/* cg-alpha-headless: which CoreGraphics alpha paths actually paint, with no window and no panel.
   Build: cc -o cg-alpha-headless cg-alpha-headless.m -framework CoreGraphics -framework IOSurface -framework CoreServices
   One line per cell: name, brightest channel, mean over the drawn rectangle. A primitive that paints
   nothing reads 0, which is the whole point: on the panel the same four draws are invisible. */
#include <CoreFoundation/CoreFoundation.h>
#include <CoreGraphics/CoreGraphics.h>
#include <IOSurface/IOSurfaceRef.h>
#include <dlfcn.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#define W 64
#define H 64

static CGContextRef black(void) {
  unsigned char *b = (unsigned char *)calloc((size_t)W * H * 4, 1);
  CGContextRef c = CGBitmapContextCreate(b, W, H, 8, W * 4, CGColorSpaceCreateDeviceRGB(),
                                         kCGImageAlphaPremultipliedLast);
  CGContextSetRGBFillColor(c, 0, 0, 0, 1);
  CGContextFillRect(c, CGRectMake(0, 0, W, H));
  return c;
}

static void report(const char *name, CGContextRef c) {
  const unsigned char *d = (const unsigned char *)CGBitmapContextGetData(c);
  size_t stride = CGBitmapContextGetBytesPerRow(c);
  int max = 0; long sum = 0; int n = 0;
  for (int y = 16; y < 48; y++) {
    for (int x = 16; x < 48; x++) {
      int v = d[(size_t)y * stride + (size_t)x * 4];
      if (v > max) max = v;
      sum += v; n++;
    }
  }
  printf("%-34s max=%3d mean=%5.1f  %s\n", name, max, (double)sum / (double)n,
         max == 0 ? "MISSING" : "ok");
}

typedef CGContextRef (*SurfaceCtxFn)(void *conn, IOSurfaceRef surf, CFDictionaryRef props);

static void cell(CGContextRef c, void (*draw)(CGContextRef)) { draw(c); report("", c); }

static void d_plain(CGContextRef c) {
  CGContextSetRGBFillColor(c, 1, 1, 1, 1);
  CGContextFillRect(c, CGRectMake(16, 16, 32, 32));
}
static void d_fill_alpha(CGContextRef c) {
  CGContextSetRGBFillColor(c, 1, 1, 1, 0.6);
  CGContextFillRect(c, CGRectMake(16, 16, 32, 32));
}
static void d_setalpha(CGContextRef c) {
  CGContextSaveGState(c);
  CGContextSetAlpha(c, 0.6);
  CGContextSetRGBFillColor(c, 1, 1, 1, 1);
  CGContextFillRect(c, CGRectMake(16, 16, 32, 32));
  CGContextRestoreGState(c);
}
static void d_layer(CGContextRef c) {
  CGContextSaveGState(c);
  CGContextBeginTransparencyLayer(c, NULL);
  CGContextSetAlpha(c, 0.6);
  CGContextSetRGBFillColor(c, 1, 1, 1, 1);
  CGContextFillRect(c, CGRectMake(16, 16, 32, 32));
  CGContextEndTransparencyLayer(c);
  CGContextRestoreGState(c);
}
static void d_layer_rect(CGContextRef c) {
  CGContextSaveGState(c);
  CGContextBeginTransparencyLayerWithRect(c, CGRectMake(16, 16, 32, 32), NULL);
  CGContextSetRGBFillColor(c, 1, 1, 1, 1);
  CGContextFillRect(c, CGRectMake(16, 16, 32, 32));
  CGContextEndTransparencyLayer(c);
  CGContextRestoreGState(c);
}
static void d_clip_mask(CGContextRef c) {
  unsigned char m[16];
  for (int i = 0; i < 16; i++) m[i] = (unsigned char)(i * 17);
  CGColorSpaceRef cs = CGColorSpaceCreateDeviceGray();
  CGDataProviderRef dp = CGDataProviderCreateWithData(NULL, m, 16, NULL);
  CGImageRef mask = CGImageMaskCreate(4, 4, 8, 8, 4, dp, NULL, false);
  CGContextSaveGState(c);
  CGContextClipToMask(c, CGRectMake(16, 16, 32, 32), mask);
  CGContextSetRGBFillColor(c, 1, 1, 1, 1);
  CGContextFillRect(c, CGRectMake(16, 16, 32, 32));
  CGContextRestoreGState(c);
  CGImageRelease(mask); CGDataProviderRelease(dp); CGColorSpaceRelease(cs);
}
static void d_screen(CGContextRef c) {
  CGContextSetRGBFillColor(c, 0.31, 0.31, 0.31, 1);
  CGContextFillRect(c, CGRectMake(16, 16, 32, 32));
  CGContextSaveGState(c);
  CGContextSetBlendMode(c, kCGBlendModeScreen);
  CGContextSetRGBFillColor(c, 0.6, 0.6, 0.6, 1);
  CGContextFillRect(c, CGRectMake(16, 16, 32, 32));
  CGContextRestoreGState(c);
}
static void d_image_alpha(CGContextRef c) {
  unsigned char *ib = (unsigned char *)calloc(8 * 8 * 4, 1);
  for (int i = 0; i < 64; i++) { ib[i*4] = 255; ib[i*4+1] = 255; ib[i*4+2] = 255; ib[i*4+3] = 255; }
  CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
  CGDataProviderRef dp = CGDataProviderCreateWithData(NULL, ib, 8*8*4, NULL);
  CGImageRef im = CGImageCreate(8, 8, 8, 32, 32, cs, kCGImageAlphaPremultipliedLast, dp, NULL, kCGRenderingIntentDefault, false);
  CGContextSaveGState(c);
  CGContextSetAlpha(c, 0.6);
  CGContextDrawImage(c, CGRectMake(16, 16, 32, 32), im);
  CGContextRestoreGState(c);
  CGImageRelease(im); CGDataProviderRelease(dp); CGColorSpaceRelease(cs); free(ib);
}

int main(int argc, char **argv) {
  setvbuf(stdout, NULL, _IONBF, 0);
  struct { const char *n; void (*d)(CGContextRef); } cells[] = {
    { "1 plain fill", d_plain },
    { "2 fill colour a .6", d_fill_alpha },
    { "3 setAlpha .6", d_setalpha },
    { "4 transparency layer .6", d_layer },
    { "5 transparency layer w/ rect", d_layer_rect },
    { "6 clip to mask", d_clip_mask },
    { "7 screen blend", d_screen },
    { "8 image at setAlpha .6", d_image_alpha },
  };
  for (unsigned i = 0; i < sizeof(cells)/sizeof(cells[0]); i++) {
    CGContextRef c = black();
    cells[i].d(c);
    report(cells[i].n, c);
    CGContextRelease(c);
  }

  if (!getenv("CGALPHA_IOGPU")) return 0;   /* the iosurface arm is opt-in: the context maker is SPI */
  void *h = dlopen("/System/Library/Frameworks/CoreGraphics.framework/CoreGraphics", RTLD_NOW);
  SurfaceCtxFn mk = (SurfaceCtxFn)dlsym(h ? h : RTLD_DEFAULT, "CGContextCreateWithIOSurface");
  if (!mk) mk = (SurfaceCtxFn)dlsym(h ? h : RTLD_DEFAULT, "CGIOSurfaceContextCreate");
  if (!mk) { printf("%-34s skip (no symbol)\n", "9 iosurface context"); return 0; }
  uint32_t fourcc = 'BGRA';
  CFMutableDictionaryRef props = CFDictionaryCreateMutable(NULL, 0, &kCFTypeDictionaryKeyCallBacks, &kCFTypeDictionaryValueCallBacks);
  CFNumberRef fmt = CFNumberCreate(NULL, kCFNumberSInt32Type, &fourcc);
  CFDictionarySetValue(props, CFSTR("PixelFormat"), (const void *)fmt);
  typedef IOSurfaceRef (*AllocFn)(CFAllocatorRef, size_t, size_t, size_t, size_t, size_t, size_t, CFDictionaryRef);
  void *ih = dlopen("/System/Library/Frameworks/IOSurface.framework/IOSurface", RTLD_NOW);
  AllocFn srf_alloc = (AllocFn)dlsym(ih ? ih : RTLD_DEFAULT, "IOSurfaceAlloc");
  IOSurfaceRef s = srf_alloc(kCFAllocatorDefault, 4, W, H, W * 4, 1, W * H * 4, props);
  if (!s) { printf("%-34s skip (no surface)\n", "9 iosurface context"); return 0; }
  CGContextRef sc = mk(NULL, s, NULL);
  if (!sc) { printf("%-34s skip (no context)\n", "9 iosurface context"); return 0; }
  unsigned char *b = (unsigned char *)calloc((size_t)W * H * 4, 1);
  d_plain(sc);
  const unsigned char *d = (const unsigned char *)CGBitmapContextGetData(sc);
  printf("   iosurface context stride=%zu data=%s\n", CGBitmapContextGetBytesPerRow(sc),
         d && d != (const void *)b ? "surface" : "?");
  { /* read back through a bitmap copy: the surface is the storage, so look at it directly */
    size_t stride = CGBitmapContextGetBytesPerRow(sc);
    const unsigned char *sd = (const unsigned char *)IOSurfaceGetBaseAddress(s);
    int max = 0; long sum = 0; int n = 0;
    size_t sbpr = IOSurfaceGetBytesPerRow(s);
    for (int y = 16; y < 48; y++) for (int x = 16; x < 48; x++) {
      int v = sd[(size_t)y * sbpr + (size_t)x * 4 + 2];
      if (v > max) max = v; sum += v; n++;
    }
    printf("%-34s max=%3d mean=%5.1f  %s\n", "9 iosurface plain", max, (double)sum / n, max == 0 ? "MISSING" : "ok");
    (void)stride;
  }
  free(b);
  return 0;
}

