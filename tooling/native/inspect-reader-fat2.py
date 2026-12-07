import struct
b=open('out/no-demura-control/reader.img','rb').read()
mk,kernel_size,kernel_addr,ramdisk_size,ramdisk_addr,second_size,second_addr,tags_addr,page_size,dt_size,unused=struct.unpack('<8s10I',b[:48])
off=page_size+((kernel_size+page_size-1)//page_size)*page_size
rd=b[off:off+ramdisk_size]
bps=struct.unpack('<H',rd[11:13])[0]; spc=rd[13]; rsv=struct.unpack('<H',rd[14:16])[0]; nf=rd[16]; rootent=struct.unpack('<H',rd[17:19])[0]; fatsz=struct.unpack('<H',rd[22:24])[0]
datastart=(rsv+nf*fatsz)*bps+rootent*32
def chain(start):
    out=[]; c=start
    fat_off=rsv*bps
    while c and c<0xFFF8 and len(out)<10000:
        out.append(c)
        c=struct.unpack('<H',rd[fat_off+c*2:fat_off+c*2+2])[0]
    return out
def walk(dirclus,path):
    entries=[]
    if dirclus==0:
        raw=rd[(rsv+nf*fatsz)*bps:(rsv+nf*fatsz)*bps+rootent*32]
    else:
        raw=b''.join(rd[datastart+(c)*bps*spc:datastart+(c+1)*bps*spc] for c in chain(dirclus))
    for i in range(len(raw)//32):
        e=raw[i*32:i*32+32]
        if e[0]==0: break
        if e[0]==0xE5: continue
        name=e[:11].decode('latin1').rstrip(); attr=e[11]; size=struct.unpack('<I',e[28:32])[0]; clus=struct.unpack('<H',e[26:28])[0]
        nm=name
        if attr&0x10:
            print(path+'/'+nm+'/')
            if nm not in ('.','..'): walk(clus,path+'/'+nm)
        else:
            print(path+'/'+nm,size)
walk(0,'')
