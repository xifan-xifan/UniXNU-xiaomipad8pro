import struct,sys
p='out/no-demura-control/reader.img'
b=open(p,'rb').read()
print(b[:8])
mk,kernel_size,kernel_addr,ramdisk_size,ramdisk_addr,second_size,second_addr,tags_addr,page_size,dt_size,unused=struct.unpack('<8s10I',b[:48])
print('kernel',kernel_size,'ramdisk',ramdisk_size,'second',second_size,'page',page_size,'dt',dt_size)
off=page_size
kern=b[off:off+kernel_size]
print('kernel magic',kern[:4], 'arm64', kern[0x38:0x3c])
off+=((kernel_size+page_size-1)//page_size)*page_size
rd=b[off:off+ramdisk_size]
print('ramdisk size',len(rd), rd[:8])
# find FAT by scanning for 'FAT12' or 'FAT16' signature at 0x36
import re
for m in re.finditer(b'FAT1[26]   ',rd):
    print('fat at',m.start(), rd[m.start()-0x36:m.start()-0x36+16])
