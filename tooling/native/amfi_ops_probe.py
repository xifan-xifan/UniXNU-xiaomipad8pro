import sys, struct
sys.path.insert(0,"/private/tmp/kc-preflight/scripts")
import fileset_kc
kc=fileset_kc.Kernelcache(open("/private/tmp/kc-base53.kc","rb").read())
d=kc.data
m=kc.macho("com.apple.driver.AppleMobileFileIntegrity")
seg={s["name"]:s for s in m["segments"]}
ex=seg["__TEXT_EXEC"]; elo, ehi = ex["va"], ex["va"]+ex["size"]
def dec(v):
    return kc.base + (v & 0x3fffffff)
for nm in ("__DATA_CONST","__DATA"):
    s=seg[nm]; n=s["size"]//8
    vals=[struct.unpack_from("<Q",d,s["fileoff"]+8*i)[0] for i in range(n)]
    ds=[dec(v) for v in vals]
    inhits=[i for i,x in enumerate(ds) if elo<=x<ehi]
    print(nm, "words",n,"execptr",len(inhits), "first", inhits[:5])
    if inhits:
        run=[]; best=[]
        prev=None
        for i in inhits:
            if prev is not None and i==prev+1: run.append(i)
            else:
                run=[i]
            if len(run)>len(best): best=list(run)
            prev=i
        print(" longest run", len(best), "start", best[0], "va", hex(s["va"]+8*best[0]))
        if len(best)>116:
            base_i=best[0]
            print(" initbsd target?", hex(ds[base_i+116]) if base_i+116<len(ds) else None)
