// Which Metal devices does this process see, and what would WindowServer do with them?
//
// SkyLight picks the compositor from the first device in MTLCopyAllDevices: -acceleratorPort == 0 means the software
// compositor (docs/drivers/soft-metal.md:1), which is exactly what NativeSoftMetal is built to answer. So "is the desktop
// being composited on the A830" is one question about the device list, and today nothing on the board answers it: the GPU
// legs measure clocks and frames, not the choice. This tool prints, per device, the name, the registry id, whether it
// answers -acceleratorPort and what the value is, in one line each, so a board log can say which device is first and
// whether the first one is the software port.
//
// Built on the Mac against the Metal framework (no private headers): the selector is looked up at runtime, so an SDK or an
// OS that does not have it still builds and still answers.
//
//   piano-metal-devices          one line per device, then a verdict line
#include <Foundation/Foundation.h>
#include <objc/message.h>
#include <objc/runtime.h>
#include <dlfcn.h>

typedef void *(*MTLCopyAllDevicesFn)(void);

static void describe(id device) {
  NSString *name = [device respondsToSelector:@selector(name)] ? [device name] : @"<no name>";
  unsigned long long reg = [device respondsToSelector:@selector(registryID)] ? [device registryID] : 0ULL;
  SEL port = sel_registerName("acceleratorPort");
  long long value = -1;
  const char *how = "no selector";
  if (class_respondsToSelector(object_getClass(device), port)) {
    // The ivar-backed getter returns a kern_return-shaped int on the soft device (0) and a port name on a hardware one.
    // Ask for it as a 32-bit scalar and, when that reads as zero, as an object, so neither shape is reported as nothing.
    value = ((long long (*)(id, SEL))objc_msgSend)(device, port);
    how = "u32";
  }
  printf("device name=%s registryID=%llu acceleratorPort=%s %lld\n", name.UTF8String, reg, how, value);
}

int main(int argc, const char *argv[]) {
  @autoreleasepool {
    void *handle = dlopen("/System/Library/Frameworks/Metal.framework/Metal", RTLD_LAZY);
    if (!handle) { printf("no Metal framework: %s\n", dlerror()); return 2; }
    MTLCopyAllDevicesFn copy = (MTLCopyAllDevicesFn)dlsym(handle, "MTLCopyAllDevices");
    if (!copy) { printf("no MTLCopyAllDevices symbol\n"); return 2; }
    id devices = copy();
    if (![devices isKindOfClass:[NSArray class]]) { printf("MTLCopyAllDevices did not answer an array\n"); return 2; }
    NSArray *list = (NSArray *)devices;
    printf("%lu Metal device(s)\n", (unsigned long)list.count);
    long long first = -1;
    int seen = 0;
    for (id one in list) {
      SEL port = sel_registerName("acceleratorPort");
      long long v = -1;
      if (class_respondsToSelector(object_getClass(one), port)) {
        v = ((long long (*)(id, SEL))objc_msgSend)(one, port);
      }
      if (!seen) { first = v; }
      seen++;
      describe(one);
    }
    if (!seen) { printf("verdict: NO DEVICE - WindowServer waits 30 s and aborts, nothing composites\n"); return 3; }
    if (first == 0) { printf("verdict: first device answers acceleratorPort 0 - the software compositor is what this boot gets\n"); return 0; }
    printf("verdict: first device answers acceleratorPort %lld - a hardware compositor is reachable on this boot\n", first);
    return 0;
  }
}
