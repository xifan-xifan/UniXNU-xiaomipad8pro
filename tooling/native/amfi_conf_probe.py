import sys, struct
sys.path.insert(0,"/private/tmp/kc-preflight/scripts")
import fileset_kc
kc=fileset_kc.Kernelcache(open("/private/tmp/kc-base53.kc","rb").read())
d=kc.data
name="com.apple.driver.AppleMobileFileIntegrity"
m=kc.macho(name)
seg={s["name"]:s for s in m["segments"]}
# find "AMFI" strings in __TEXT
blob=d[seg["__TEXT"]["fileoff"]:seg["__TEXT"]["fileoff"]+seg["__TEXT"]["filesize"]]
cands=[]
i=0
while True:
    i=blob.find(b"AMFI\0",i)
    if i<0: break
    cands.append(seg["__TEXT"]["va"]+i); i+=1
print("AMFI strings", [hex(c) for c in cands])
lo=seg["__DATA_CONST"]["va"]; hi=lo+seg["__DATA_CONST"]["size"]
lo2=seg["__DATA"]["va"]; hi2=lo2+seg["__DATA"]["size"]
for site,value,target,*rest in kc.chained_sites():
    if target in cands and (lo<=site<hi or lo2<=site<hi2):
        print("policy conf site", hex(site), "name va", hex(target))
        off=kc.file_offset(site,80)
        raw=d[off:off+80]
        print("  raw", raw.hex())
