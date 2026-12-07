import struct,hashlib
p='out/no-demura-control/reader.img'
b=bytearray(open(p,'rb').read())
needle=b'timeout = 60\n'
i=b.find(needle)
print('toml at',i,'count',b.count(needle))
assert i>0 and b.count(needle)==1
b[i:i+len(needle)]=b'timeout = 600\n'
# find the 8.3 dir entry and bump its size by 1
ent=b.find(b'UNIXNU~1TOM')
print('dirent at',ent)
assert ent>0
old=struct.unpack('<I',b[ent+28:ent+32])[0]
struct.pack_into('<I',b,ent+28,old+1)
print('size',old,'->',old+1)
open('out/no-demura-control/reader600.img','wb').write(b)
print(hashlib.sha256(bytes(b)).hexdigest())
