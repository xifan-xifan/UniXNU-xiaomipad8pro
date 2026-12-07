import sys, struct
sys.path.insert(0,"/private/tmp/kc-preflight/scripts")
import fileset_kc
kc=fileset_kc.Kernelcache(open("/private/tmp/kc-base53.kc","rb").read())
d=kc.data
k=kc.macho("com.apple.kernel")
ks={n:v for n,kind,sect,desc,v in kc.symbols(k)}
for t in ["_mac_policy_register","_mac_policy_unregister"]:
    print(t, hex(ks.get(t,0)))
m=kc.macho("com.apple.driver.AppleMobileFileIntegrity")
tgt=ks.get("_mac_policy_register")
calls=[]
for s in m["segments"]:
    if s["name"] not in ("__TEXT_EXEC","__TEXT"): continue
    off=s["fileoff"]; base=s["va"]; size=s["filesize"]
    for i in range(0,size-3,4):
        w=struct.unpack_from("<I",d,off+i)[0]
        if (w & 0xFC000000)==0x94000000:
            imm=w&0x3ffffff
            if imm & (1<<25): imm-=1<<26
            va=base+i
            if va+(imm<<2)==tgt: calls.append(va)
print("calls", [hex(c) for c in calls])
# also any chained site anywhere pointing to AMFI name
sva=0xfffffff007643113
for site,value,target,*rest in kc.chained_sites():
    if target==sva: print("site->name", hex(site))
