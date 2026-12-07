import sys, struct
sys.path.insert(0,"/private/tmp/kc-preflight/scripts")
import fileset_kc
kc=fileset_kc.Kernelcache(open("/private/tmp/kc-base53.kc","rb").read())
d=kc.data
m=kc.macho("com.apple.driver.AppleMobileFileIntegrity")
seg={s["name"]:s for s in m["segments"]}
ex=seg["__TEXT_EXEC"]; elo,ehi=ex["va"],ex["va"]+ex["size"]
print("amfi exec", hex(elo), hex(ehi))
def dec(v): return kc.base+(v&0x3fffffff)
for nm in ("__DATA_CONST","__DATA"):
    s=seg[nm]; n=s["size"]//8
    ds=[dec(struct.unpack_from("<Q",d,s["fileoff"]+8*i)[0]) for i in range(n)]
    ok=[1 if elo<=x<ehi else 0 for x in ds]
    best=(0,0)
    cur=sum(ok[:335])
    for i in range(1,n-335):
        cur+=ok[i+334]-ok[i-1]
        if cur>best[0]: best=(cur,i)
    print(nm,"best window",best, "va", hex(s["va"]+8*best[1]))
    if best[0]:
        b=best[1]
        print("  idx116", hex(ds[b+116]), "nonzero ratio", sum(ok[b:b+335]))
        for k in range(110,122): print("   ",k,hex(ds[b+k]))
