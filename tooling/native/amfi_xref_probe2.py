import sys, struct
sys.path.insert(0,"/private/tmp/kc-preflight/scripts")
import fileset_kc
kc=fileset_kc.Kernelcache(open("/private/tmp/kc-base53.kc","rb").read())
d=kc.data
m=kc.macho("com.apple.driver.AppleMobileFileIntegrity")
targets={0xfffffff00764124e:b"AKSKernelServices",0xfffffff007643233:b"amfi_get_out_of_my_way"}
chain={}
for site,value,tgt,*rest in kc.chained_sites():
    if tgt in targets: chain[site]=targets[tgt]
print("chain sites", {hex(k):v for k,v in chain.items()})
hits=[]
for s in m["segments"]:
    if s["name"] not in ("__TEXT","__TEXT_EXEC"): continue
    off=s["fileoff"]; base=s["va"]; size=s["filesize"]
    regs={}
    for i in range(0,size-3,4):
        w=struct.unpack_from("<I",d,off+i)[0]; va=base+i
        if (w & 0x9F000000)==0x90000000:
            rd=w&31; imm=((w>>5)&0x7ffff)<<2|((w>>29)&3)
            if imm & (1<<20): imm-=1<<21
            regs[rd]=va+(imm<<12); continue
        rn=(w>>5)&31
        if rn in regs and regs[rn] is not None:
            pg=regs[rn]
            if (w & 0xFFC00000)==0xF9400000:
                a=pg+((w>>10)&0xfff)*8
                if a in chain: hits.append((hex(va),"ldr",chain[a],hex(a)))
            elif (w & 0xFF800000)==0x91000000:
                imm=(w>>10)&0xfff
                if (w>>22)&1: imm<<=12
                if pg+imm in chain: hits.append((hex(va),"add",chain[pg+imm]))
print(hits)
