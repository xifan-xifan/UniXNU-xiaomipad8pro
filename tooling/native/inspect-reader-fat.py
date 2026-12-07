import struct
b=open('out/no-demura-control/reader.img','rb').read()
mk,kernel_size,kernel_addr,ramdisk_size,ramdisk_addr,second_size,second_addr,tags_addr,page_size,dt_size,unused=struct.unpack('<8s10I',b[:48])
off=page_size+((kernel_size+page_size-1)//page_size)*page_size
rd=b[off:off+ramdisk_size]
bps=struct.unpack('<H',rd[11:13])[0]; spc=rd[13]; rsv=struct.unpack('<H',rd[14:16])[0]; nf=rd[16]; rootent=struct.unpack('<H',rd[17:19])[0]; totsec16=struct.unpack('<H',rd[19:21])[0]; fatsz=struct.unpack('<H',rd[22:24])[0]
print('bps',bps,'spc',spc,'rsv',rsv,'nf',nf,'rootent',rootent,'tot16',totsec16,'fatsz',fatsz)
root_off=(rsv+nf*fatsz)*bps
for i in range(rootent):
    e=rd[root_off+i*32:root_off+i*32+32]
    if e[0]==0: break
    if e[0]==0xE5: continue
    name=e[:11].decode('latin1').rstrip(); attr=e[11]; size=struct.unpack('<I',e[28:32])[0]; clus=struct.unpack('<H',e[26:28])[0]
    print(hex(attr),name,'clus',clus,'size',size)
