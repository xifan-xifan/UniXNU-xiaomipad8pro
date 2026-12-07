import sys
raw=open(sys.argv[1],'rb').read()
size=len(raw); base=256; n=11
cap=(size-base)//n
cs=[raw[base+k*cap:base+(k+1)*cap] for k in range(n)]
b0=b1=b2=b3=0
for x in cs:
    v=int.from_bytes(x,'little')
    c0=b0&v; b0^=v
    c1=b1&c0; b1^=c0
    c2=b2&c1; b2^=c1
    b3^=c2
m=(1<<(8*cap))-1
out=0
for k in range(n+1):
    for j,bit in enumerate((b0,b1,b2,b3)):
        if (k>>j)&1: m2=bit
        else: m2=~bit
        if k>=6:
            out |= (m & m2)
    m &= (0)  # not used
out=out & ((1<<(8*cap))-1)
data=out.to_bytes(cap,'little')
sys.stdout.buffer.write(data)
