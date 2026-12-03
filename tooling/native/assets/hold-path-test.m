// Does the board's display hold work end to end, and does the render server reach it?
//
// The process runs under the name WindowServer, because that name is what both the frontend's gate and the kernel's
// isRenderServer accept, and its calling thread carries the name CoreAnimation gives its display thread; the only Metal call
// is the hold path itself. machdep.piano_gpu_hold going from 0 tickets to 6 proves the whole chain - gate, connection of its
// own, admitted selector, kernel ticket, end on didSchedule - and leaves the render server as the only thing that could still
// be failing to ask. Build it and run it as:
//   cc -arch arm64 -Wall -ObjC tooling/native/assets/hold-path-test.m -framework Foundation -framework Metal -o WindowServer
//   codesign -f -s - WindowServer
//   scp WindowServer root@<board>:/Users/Shared/WindowServer && ssh -p 2222 root@<board> /Users/Shared/WindowServer
#import <Foundation/Foundation.h>
#import <Metal/Metal.h>
#import <objc/message.h>
#include <pthread.h>
#include <stdio.h>
#include <sys/sysctl.h>
#include <unistd.h>
static void holdline(const char *tag) {
  char buf[256]; size_t n = sizeof buf - 1;
  if (sysctlbyname("machdep.piano_gpu_hold", buf, &n, NULL, 0) == 0) { buf[n] = 0; printf("%-7s %s\n", tag, buf); }
  else printf("%-7s no machdep.piano_gpu_hold (%d)\n", tag, errno);
}
int main(void) {
  @autoreleasepool {
    printf("progname %s pid %d\n", getprogname(), getpid());
    holdline("before");
    id<MTLDevice> dev = MTLCreateSystemDefaultDevice();
    printf("device %s\n", dev ? [[dev name] UTF8String] : "none");
    if (!dev) return 2;
    id<MTLCommandQueue> queue = [dev newCommandQueue];
    printf("queue %p\n", (void *)queue);
    pthread_setname_np("com.apple.coreanimation.display.external-0");
    char name[64] = {};
    pthread_getname_np(pthread_self(), name, sizeof name);
    printf("thread %s\n", name);
    id<MTLCommandBuffer> cb = [queue commandBuffer];
    SEL hold = sel_registerName("commitAndWaitUntilSubmitted");
    printf("class %s responds=%d\n", object_getClassName(cb), (int)[cb respondsToSelector:hold]);
    holdline("created");
    if ([cb respondsToSelector:hold]) {
      for (int i = 0; i < 5; i++) {
        id<MTLCommandBuffer> one = [queue commandBuffer];
        BOOL r = ((BOOL (*)(id, SEL))objc_msgSend)(one, hold);
        printf("call %d -> %d\n", i, (int)r);
      }
    }
    holdline("after");
  }
  return 0;
}
