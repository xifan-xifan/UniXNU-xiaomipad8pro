import sys, struct
sys.path.insert(0,"/private/tmp/kc-preflight/scripts")
import fileset_kc
kc=fileset_kc.Kernelcache(open("/private/tmp/kc-base53.kc","rb").read())
d=kc.data
name="com.apple.driver.AppleMobileFileIntegrity"
m=kc.macho(name)
print("segments:")
for s in m["segments"]:
    print(" ", s["name"], hex(s["va"]), hex(s["size"]), hex(s["fileoff"]), hex(s["filesize"]))
syms=kc.symbols(m)
print("symbols", len(syms))
for t in [b"AKSKernelServices", b"amfi_get_out_of_my_way"]:
    print("=== string", t)
    for s in m["segments"]:
        blob=d[s["fileoff"]:s["fileoff"]+s["filesize"]]
        start=0
        while True:
            i=blob.find(t,start)
            if i<0: break
            print("  hit", s["name"], hex(s["va"]+i), repr(blob[i:i+80].split(b"\0")[0]))
            start=i+1
ex=[s for s in m["segments"] if s["name"]=="__TEXT_EXEC"]
if ex:
    seg=ex[0]
    base=seg["va"]; off=seg["fileoff"]; size=seg["filesize"]
    # target string VAs
    tgt={}
    for s in m["segments"]:
        blob=d[s["fileoff"]:s["fileoff"]+s["filesize"]]
        for t in [b"AKSKernelServices", b"amfi_get_out_of_my_way"]:
            i=blob.find(t)
            if i>=0: tgt[s["va"]+i]=t
    regs={}
    hits={}
    for i in range(0,size-3,4):
        w=struct.unpack_from("<I",d,off+i)[0]; va=base+i
        if (w & 0x9F000000)==0x90000000:
            rd=w&31; immlo=(w>>29)&3; immhi=(w>>5)&0x7ffff
            imm=(immhi<<2)|immlo
            if imm & (1<<20): imm-=1<<21
            regs[rd]=va+(imm<<12)
        elif (w & 0xFF800000)==0x91000000:
            rd=w&31; rn=(w>>5)&31; imm12=(w>>10)&0xfff; sh=(w>>22)&1
            if sh: imm12<<=12
            if rn in regs and regs[rn] is not None:
                t=regs[rn]+imm12
                if t in tgt:
                    hits.setdefault(tgt[t],[]).append(va)
    for t,hs in hits.items():
        print("=== xref to", t, [hex(h) for h in hs][:20])
        for h in hs[:6]:
            srt=sorted([(v,n) for n,kind,sect,desc,v in syms if v<=h])
            near=srt[-1] if srt else None
            print("   at", hex(h), "near", near)
