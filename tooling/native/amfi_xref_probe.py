import sys, struct
sys.path.insert(0,"/private/tmp/kc-preflight/scripts")
import fileset_kc
kc=fileset_kc.Kernelcache(open("/private/tmp/kc-base53.kc","rb").read())
d=kc.data
m=kc.macho("com.apple.driver.AppleMobileFileIntegrity")
targets={0xfffffff00764124e:b"AKSKernelServices",0xfffffff007643233:b"amfi_get_out_of_my_way"}
seg=[s for s in m["segments"] if s["name"] in ("__TEXT","__TEXT_EXEC")]
hits=[]
for s in seg:
    off=s["fileoff"]; base=s["va"]; size=s["filesize"]
    regs={}
    for i in range(0,size-3,4):
        w=struct.unpack_from("<I",d,off+i)[0]; va=base+i
        if (w & 0x9F000000)==0x90000000:
            rd=w&31; imm=((w>>5)&0x7ffff)<<2|((w>>29)&3)
            if imm & (1<<20): imm-=1<<21
            regs[rd]=va+(imm<<12); continue
        if (w & 0x9F000000)==0x10000000:  # adr
            rd=w&31; imm=((w>>5)&0x7ffff)<<2|((w>>29)&3)
            if imm & (1<<20): imm-=1<<21
            v=va+imm
            if v in targets: hits.append((hex(va),"adr",targets[v]))
            continue
        rn=(w>>5)&31
        if rn in regs and regs[rn] is not None:
            pg=regs[rn]
            if (w & 0xFFC00000)==0xF9400000:
                imm=((w>>10)&0xfff)*8
                a=pg+imm
                raw=struct.unpack_from("<Q",d,kc.file_offset(a,8))[0]
                if raw in targets: hits.append((hex(va),"ldr",targets[raw]))
                elif a in targets: hits.append((hex(va),"ldr-direct",targets[a]))
            elif (w & 0xFF800000)==0x91000000:
                imm=(w>>10)&0xfff
                if (w>>22)&1: imm<<=12
                a=pg+imm
                if a in targets: hits.append((hex(va),"add",targets[a]))
print(hits)
