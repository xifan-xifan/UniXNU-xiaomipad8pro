import sys, struct
sys.path.insert(0,"/private/tmp/kc-preflight/scripts")
import fileset_kc
kc=fileset_kc.Kernelcache(open("/private/tmp/kc-base53.kc","rb").read())
d=kc.data
targets={0xfffffff00764124e:"AKSKernelServices",0xfffffff007643233:"amfi_get_out_of_my_way"}
hits=[]
for name in kc.entries:
    try: m=kc.macho(name)
    except Exception: continue
    for s in m["segments"]:
        if not s["name"].startswith("__TEXT"): continue
        off=s["fileoff"]; base=s["va"]; size=s["filesize"]
        if size==0: continue
        regs={}
        for i in range(0,size-3,4):
            w=struct.unpack_from("<I",d,off+i)[0]; va=base+i
            if (w & 0x9F000000)==0x90000000:
                rd=w&31; imm=((w>>5)&0x7ffff)<<2|((w>>29)&3)
                if imm&(1<<20): imm-=1<<21
                regs[rd]=va+(imm<<12); continue
            rn=(w>>5)&31
            if rn in regs and regs[rn] is not None:
                pg=regs[rn]
                if (w & 0xFF800000)==0x91000000:
                    imm=(w>>10)&0xfff
                    if (w>>22)&1: imm<<=12
                    a=pg+imm
                    if a in targets: hits.append((name,hex(va),targets[a]))
print(len(hits))
for h in hits[:20]: print(h)
