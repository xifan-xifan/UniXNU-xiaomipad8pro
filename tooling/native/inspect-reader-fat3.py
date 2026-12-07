import struct
def fat(img):
    b=open(img,'rb').read()
    mk,ks,ka,rs,ra,ss,sa,ta,ps,ds,un=struct.unpack('<8s10I',b[:48])
    off=ps+((ks+ps-1)//ps)*ps
    rd=b[off:off+rs]
    bps=struct.unpack('<H',rd[11:13])[0]; spc=rd[13]; rsv=struct.unpack('<H',rd[14:16])[0]; nf=rd[16]
    rootent=struct.unpack('<H',rd[17:19])[0]; fatsz=struct.unpack('<H',rd[22:24])[0]
    root=(rsv+nf*fatsz)*bps; data=root+rootent*32; fatoff=rsv*bps
    def chain(c):
        out=[]
        while 2<=c<0xFFF8:
            out.append(c); c=struct.unpack('<H',rd[fatoff+c*2:fatoff+c*2+2])[0]
        return out
    def readclus(c): return b''.join(rd[data+(x-2)*bps*spc:data+(x-2)*bps*spc+bps*spc] for x in chain(c))
    def entries(raw):
        out=[]
        for i in range(len(raw)//32):
            e=raw[i*32:i*32+32]
            if e[0]==0: break
            if e[0]==0xE5 or e[11]&0x08: continue
            out.append((e[:11].decode('latin1').rstrip(), e[11], struct.unpack('<H',e[26:28])[0], struct.unpack('<I',e[28:32])[0]))
        return out
    return b,rd,bps,spc,root,data,entries,readclus
for img in ('out/no-demura-control/reader.img','out/no-demura-control/reader600.img'):
    b,rd,bps,spc,root,data,entries,readclus=fat(img)
    print('==',img)
    for n,a,c,s in entries(rd[root:root+512*32]):
        print(' ',n,'attr',hex(a),'clus',c,'size',s)
        if n=='EFI':
            for n2,a2,c2,s2 in entries(readclus(c)):
                print('   ',n2,'attr',hex(a2),'clus',c2,'size',s2)
                if a2&0x10 and n2 not in ('.','..'):
                    for n3,a3,c3,s3 in entries(readclus(c2)):
                        print('     ',n3,'attr',hex(a3),'clus',c3,'size',s3)
                        if a3&0x10 and n3 not in ('.','..'):
                            for n4,a4,c4,s4 in entries(readclus(c3)):
                                print('       ',n4,'attr',hex(a4),'clus',c4,'size',s4)
