// SPDX-License-Identifier: MIT
// hold-roundtrip: what does one user-client call to the accelerator cost the caller, by the shape of the call?
//
// The render server spends ~12 ms of every frame inside displayhold's tunnel call, while the kernel says it held that call for
// 1 us (machdep.piano_gpu_tunnels "; held n=… avg=1us max=25us"). So the wait is between the caller and our handler, and the
// candidates are the memory descriptors a structure method sets up around the caller's buffers, the message itself, or the
// thread's turn afterwards. This measures the same selector with the buffers on the stack, on the heap, and with no buffers at
// all, plus the real hold op (refused to anyone but the render server, and the round trip is what is being timed).
#include <stdio.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <IOKit/IOKitLib.h>

#define TUNNEL_MAGIC 0x4e544e4cu
#define PROBE_METHOD 0xffffffffu
#define HOLD_METHOD  0x720au

static uint64_t nowNs(void)
{
    struct timespec ts;
    clock_gettime(CLOCK_UPTIME_RAW,&ts);
    return (uint64_t)ts.tv_sec*1000000000ull+(uint64_t)ts.tv_nsec;
}
static int cmpU64(const void *a,const void *b)
{
    const uint64_t x=*(const uint64_t *)a,y=*(const uint64_t *)b;
    return x<y?-1:(x>y?1:0);
}
static void report(const char *what,uint64_t *s,size_t n,uint64_t total,kern_return_t last)
{
    qsort(s,n,sizeof *s,cmpU64);
    printf("%-18s n=%zu avg=%7.2fus p50=%7.2f p99=%7.2f max=%8.2f last=%08x\n",what,n,
        (double)total/(double)n/1000.0,(double)s[n/2]/1000.0,(double)s[(n*99)/100]/1000.0,(double)s[n-1]/1000.0,last);
}

int main(int argc,char **argv)
{
    const unsigned long iters=(argc>1)?strtoul(argv[1],0,10):2000ul;
    io_service_t svc=IOServiceGetMatchingService(kIOMainPortDefault,IOServiceMatching("AGXAccelerator"));
    if(!svc) svc=IOServiceGetMatchingService(kIOMainPortDefault,IOServiceMatching("IOAcceleratorES"));
    if(!svc) { printf("no accelerator service\n"); return 2; }
    io_connect_t conn=0;
    kern_return_t kr=IOServiceOpen(svc,mach_task_self(),0x4149,&conn);
    IOObjectRelease(svc);
    if(kr) { printf("IOServiceOpen 0x4149 -> %08x\n",kr); return 3; }
    uint32_t sel=0xffffffffu;
    for(uint32_t s=0;s<256;s++) {
        uint32_t in[2]={TUNNEL_MAGIC,PROBE_METHOD};
        if(IOConnectCallStructMethod(conn,s,in,sizeof in,NULL,0)==0) { sel=s; break; }
    }
    if(sel==0xffffffffu) { printf("no admitted tunnel selector\n"); return 4; }
    uint64_t *s=(uint64_t *)malloc(sizeof *s*iters);
    uint64_t *heapIn=(uint64_t *)malloc(64),*heapOut=(uint64_t *)malloc(64);
    if(!s||!heapIn||!heapOut) { printf("out of memory\n"); return 5; }
    memset(heapIn,0,64); memset(heapOut,0,64);
    printf("connection %u selector %u, %lu calls per shape\n",conn,sel,iters);
    uint64_t total=0; kern_return_t last=0;
    for(unsigned long i=0;i<iters;i++) {
        uint32_t in[4]={TUNNEL_MAGIC,PROBE_METHOD,0,0}; uint64_t out=0; size_t size=sizeof out, inSize=sizeof in;
        const uint64_t t=nowNs(); last=IOConnectCallStructMethod(conn,sel,in,inSize,&out,&size);
        const uint64_t d=nowNs()-t; s[i]=d; total+=d;
    }
    report("struct on stack",s,iters,total,last);
    total=0;
    for(unsigned long i=0;i<iters;i++) {
        size_t size=8; heapIn[0]=TUNNEL_MAGIC; heapIn[1]=PROBE_METHOD; heapIn[2]=0; heapIn[3]=0;
        const uint64_t t=nowNs(); last=IOConnectCallStructMethod(conn,sel,heapIn,16,heapOut,&size);
        const uint64_t d=nowNs()-t; s[i]=d; total+=d;
    }
    report("struct on heap",s,iters,total,last);
    total=0;
    for(unsigned long i=0;i<iters;i++) {
        size_t size=8; heapIn[0]=TUNNEL_MAGIC; heapIn[1]=HOLD_METHOD; heapIn[2]=0; heapIn[3]=0;
        const uint64_t t=nowNs(); last=IOConnectCallStructMethod(conn,sel,heapIn,16,heapOut,&size);
        const uint64_t d=nowNs()-t; s[i]=d; total+=d;
    }
    report("hold op (refused)",s,iters,total,last);
    total=0;
    for(unsigned long i=0;i<iters;i++) {
        uint64_t sc[6]={TUNNEL_MAGIC,PROBE_METHOD,0,0,0,0},out[6]={0,0,0,0,0,0};
        uint32_t scnt=6,ocnt=6;
        const uint64_t t=nowNs(); last=IOConnectCallScalarMethod(conn,sel,sc,scnt,out,&ocnt);
        const uint64_t d=nowNs()-t; s[i]=d; total+=d;
    }
    report("scalar",s,iters,total,last);
    total=0;
    for(unsigned long i=0;i<iters;i++) { const uint64_t t=nowNs(); s[i]=nowNs()-t; total+=s[i]; }
    report("clock pair",s,iters,total,0);
    return 0;
}