// Which Metal devices does this process see, and what would WindowServer do with them?
//
// SkyLight picks the compositor from the first device in MTLCopyAllDevices: -acceleratorPort == 0 means the software
// compositor (docs/drivers/soft-metal.md:1), which is exactly what NativeSoftMetal is built to answer. So "is the desktop
// being composited on the A830" is one question about the device list, and today nothing on the board answers it: the GPU
// legs measure clocks and frames, not the choice. This tool prints, per device, the name, the registry id, whether it
// answers -acceleratorPort and what the value is, in one line each, so a board log can say which device is first and
// whether the first one is the software port.
//
// Built on the Mac with no framework link and no private headers (clang -framework Foundation -o ...): Metal is dlopen'd
// and both selectors are looked up at runtime, so an SDK or an OS that does not have them still builds and still answers.
//
//   piano-metal-devices          one line per device, then a verdict line
#include <Foundation/Foundation.h>
#include <objc/message.h>
#include <objc/runtime.h>
#include <dlfcn.h>

typedef void *(*MTLCopyAllDevicesFn)(void);

static uint64_t callU64(id device, const char *selectorName) {
  SEL sel = sel_registerName(selectorName);
  if (!class_respondsToSelector(object_getClass(device), sel)) { return 0; }
  return ((uint64_t (*)(id, SEL))objc_msgSend)(device, sel);
}

static int responds(id device, const char *selectorName) {
  return class_respondsToSelector(object_getClass(device), sel_registerName(selectorName));
}

static void describe(id device) {
  NSString *name = [device respondsToSelector:@selector(name)] ? [device name] : @"<no name>";
  uint64_t reg = responds(device, "registryID") ? callU64(device, "registryID") : 0ULL;
  int hasPort = responds(device, "acceleratorPort");
  long long port = hasPort ? (long long)callU64(device, "acceleratorPort") : -1;
  printf("device name=%s registryID=%llu acceleratorPort=%s %lld\n",
         name.UTF8String, (unsigned long long)reg, hasPort ? "answered" : "no selector", port);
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
    for (unsigned long i = 0; i < list.count; i++) {
      id one = [list objectAtIndex:i];
      describe(one);
      if (i == 0) { first = responds(one, "acceleratorPort") ? (long long)callU64(one, "acceleratorPort") : -1; }
    }
    if (list.count == 0) { printf("verdict: NO DEVICE - WindowServer waits 30 s and aborts, nothing composites\n"); return 3; }
    if (first == 0) { printf("verdict: first device answers acceleratorPort 0 - the software compositor is what this boot gets\n"); return 0; }
    printf("verdict: first device answers acceleratorPort %lld - a hardware compositor is reachable on this boot\n", first);
    return 0;
  }
}
