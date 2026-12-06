/* cg-surface-alpha: does CoreGraphics paint a transparency layer when the destination is an IOSurface?
   WebKit paints its tiles into IOSurface-backed bitmaps, and four of the fifteen ink-ladder probes
   (element opacity, parent opacity, mask-image, blend isolation) reach the panel as nothing while the
   same probes with a composited layer arrive at the right 153. In a malloc-backed bitmap both CG and
   this board are byte-identical to a MacBook (cg-alpha-headless), so the remaining CPU-side question is
   the memory kind: does the group survive when the backing store is a surface?
   Build: cc -o cg-surface-alpha cg-surface-alpha.m -framework CoreGraphics -framework CoreServices
   Run on the build Mac first (the reference), then on the board; the lines print in pairs. */
#include <CoreFoundation/CoreFoundation.h>
#include <CoreGraphics/CoreGraphics.h>
#include <dlfcn.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#define W 64
#define H 64

typedef void *SurfaceRef;
typedef SurfaceRef (*AllocFn)(CFAllocatorRef, size_t, size_t, size_t, size_t, size_t, size_t, CFDictionaryRef);
typedef void *(*LockFn)(SurfaceRef, unsigned int, void *);
typedef void (*UnlockFn)(SurfaceRef, unsigned int, void *);
typedef void *(*BaseFn)(SurfaceRef);
typedef size_t (*SizeFn)(SurfaceRef);

static AllocFn srf_alloc; static LockFn srf_lock; static UnlockFn srf_unlock; static BaseFn srf_base; static SizeFn srf_bpr;

static void (*d_plain)(CGContextRef);
static void fill_plain(CGContextRef c) { CGContextSetRGBFillColor(c, 1, 1, 1, 1); CGContextFillRect(c, CGRectMake(16, 16, 32, 32)); }
static void fill_alpha60(CGContextRef c) { CGContextSetRGBFillColor(c, 1, 1, 1, 0.6); CGContextFillRect(c, CGRectMake(16, 16, 32, 32)); }
static void setalpha60(CGContextRef c) {
  CGContextSaveGState(c); CGContextSetAlpha(c, 0.6);
  CGContextSetRGBFillColor(c, 1, 1, 1, 1); CGContextFillRect(c, CGRectMake(16, 16, 32, 32));
  CGContextRestoreGState(c);
}
static void layer60(CGContextRef c) {
  CGContextSaveGState(c); CGContextBeginTransparencyLayer(c, NULL); CGContextSetAlpha(c, 0.6);
  CGContextSetRGBFillColor(c, 1, 1, 1, 1); CGContextFillRect(c, CGRectMake(16, 16, 32, 32));
  CGContextEndTransparencyLayer(c); CGContextRestoreGState(c);
}
static void clip_mask(CGContextRef c) {
  static unsigned char m[16];
  for (int i = 0; i < 16; i++) m[i] = (unsigned char)(i * 17);
  CGColorSpaceRef cs = CGColorSpaceCreateDeviceGray();
  CGDataProviderRef dp = CGDataProviderCreateWithData(NULL, m, 16, NULL);
  CGImageRef mask = CGImageMaskCreate(4, 4, 8, 8, 4, dp, NULL, false);
  CGContextSaveGState(c);
  CGContextClipToMask(c, CGRectMake(16, 16, 32, 32), mask);
  CGContextSetRGBFillColor(c, 1, 1, 1, 1); CGContextFillRect(c, CGRectMake(16, 16, 32, 32));
  CGContextRestoreGState(c);
  CGImageRelease(mask); CGDataProviderRelease(dp); CGColorSpaceRelease(cs);
}
static void screen_blend(CGContextRef c) {
  CGContextSetRGBFillColor(c, 0.31, 0.31, 0.31, 1); CGContextFillRect(c, CGRectMake(16, 16, 32, 32));
  CGContextSaveGState(c); CGContextSetBlendMode(c, kCGBlendModeScreen);
  CGContextSetRGBFillColor(c, 0.6, 0.6, 0.6, 1); CGContextFillRect(c, CGRectMake(16, 16, 32, 32));
  CGContextRestoreGState(c);
}

static int read_max(const unsigned char *d, size_t stride) {
  int max = 0;
  for (int y = 16; y < 48; y++) for (int x = 16; x < 48; x++) {
    int v = d[(size_t)y * stride + (size_t)x * 4];
    if (v > max) max = v;
  }
  return max;
}

int main(void) {
  setvbuf(stdout, NULL, _IONBF, 0);
  void *h = dlopen("/System/Library/Frameworks/IOSurface.framework/IOSurface", RTLD_NOW);
  void *cv = dlopen("/System/Library/Frameworks/CoreVideo.framework/CoreVideo", RTLD_NOW);
  typedef int (*PBCreate)(CFAllocatorRef, size_t, size_t, uint32_t, CFDictionaryRef, void **);
  typedef SurfaceRef (*GetSurfFn)(void *);
  typedef void *(*PBBaseFn)(void *);
  typedef size_t (*PBSizeFn)(void *);
  PBCreate pb_create = cv ? (PBCreate)dlsym(cv, "CVPixelBufferCreate") : NULL;
  GetSurfFn pb_surf = cv ? (GetSurfFn)dlsym(cv, "CVPixelBufferGetIOSurface") : NULL;
  PBBaseFn pb_base = cv ? (PBBaseFn)dlsym(cv, "CVPixelBufferGetBaseAddress") : NULL;
  PBSizeFn pb_bpr = cv ? (PBSizeFn)dlsym(cv, "CVPixelBufferGetBytesPerRow") : NULL;
  typedef int (*PBLockFn)(void *, unsigned int);
  PBLockFn pb_lock = cv ? (PBLockFn)dlsym(cv, "CVPixelBufferLockBaseAddress") : NULL;
  PBLockFn pb_unlock = cv ? (PBLockFn)dlsym(cv, "CVPixelBufferUnlockBaseAddress") : NULL;
  srf_base = (BaseFn)dlsym(h ? h : RTLD_DEFAULT, "IOSurfaceGetBaseAddress");
  srf_bpr = (SizeFn)dlsym(h ? h : RTLD_DEFAULT, "IOSurfaceGetBytesPerRow");
  if (!pb_create || !pb_surf || !pb_base || !pb_bpr || !pb_lock) { printf("missing CoreVideo pixel-buffer symbols (cv=%p)\n", cv); return 1; }
  uint32_t bgra = 0x42475241;   /* kCVPixelFormatType_32BGRA */
  CFMutableDictionaryRef surfprops = CFDictionaryCreateMutable(NULL, 0, &kCFTypeDictionaryKeyCallBacks, &kCFTypeDictionaryValueCallBacks);
  CFMutableDictionaryRef attrs = CFDictionaryCreateMutable(NULL, 0, &kCFTypeDictionaryKeyCallBacks, &kCFTypeDictionaryValueCallBacks);
  CFDictionarySetValue(attrs, CFSTR("IOSurfaceProperties"), surfprops);

  struct { const char *n; void (*d)(CGContextRef); } cells[] = {
    { "plain fill", fill_plain }, { "fill colour a .6", fill_alpha60 }, { "setAlpha .6", setalpha60 },
    { "transparency layer .6", layer60 }, { "clip to mask", clip_mask }, { "screen blend", screen_blend },
  };
  unsigned n = sizeof(cells) / sizeof(cells[0]);

  for (unsigned i = 0; i < n; i++) {
    /* malloc-backed control */
    unsigned char *mem = (unsigned char *)calloc((size_t)W * H * 4, 1);
    CGContextRef mc = CGBitmapContextCreate(mem, W, H, 8, W * 4, CGColorSpaceCreateDeviceRGB(), kCGImageAlphaPremultipliedLast);
    CGContextSetRGBFillColor(mc, 0, 0, 0, 1); CGContextFillRect(mc, CGRectMake(0, 0, W, H));
    cells[i].d(mc);
    int mmax = read_max(mem, (size_t)W * 4);
    CGContextRelease(mc); free(mem);

    /* surface-backed arm: a pixel buffer is the public way onto an IOSurface on macOS */
    void *pb = NULL;
    int smax = -1; int sbytes = 0;
    if (pb_create(kCFAllocatorDefault, W, H, bgra, attrs, &pb) == 0 && pb) {
      SurfaceRef s = pb_surf(pb);
      pb_lock(pb, 0);
      unsigned char *sd = (unsigned char *)pb_base(pb);
      sbytes = (int)pb_bpr(pb);
      int same = s && srf_base && srf_base(s) == (void *)sd;
      CGContextRef sc = CGBitmapContextCreate(sd, W, H, 8, (size_t)sbytes, CGColorSpaceCreateDeviceRGB(), kCGImageAlphaPremultipliedLast);
      if (sc) {
        CGContextSetRGBFillColor(sc, 0, 0, 0, 1); CGContextFillRect(sc, CGRectMake(0, 0, W, H));
        cells[i].d(sc);
        smax = read_max(sd, (size_t)sbytes);
        CGContextRelease(sc);
      }
      if (pb_unlock) pb_unlock(pb, 0);
      if (!same) smax = -2;
    }
    printf("%-22s malloc=%3d surface=%3d  %s\n", cells[i].n, mmax, smax,
           smax < 0 ? (char *)"skip" : (mmax == smax ? "same" : "DIFFERENT"));
  }
  return 0;
}

