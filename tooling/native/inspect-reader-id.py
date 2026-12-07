import struct,hashlib
for img in ('out/no-demura-control/reader.img','out/no-demura-control/reader600.img'):
    b=open(img,'rb').read()
    ks,ka,rs,ra,ss,sa,ta,ps,hv,osv=struct.unpack('<10I',b[8:48])
    print(img,'hv',hv,'page',ps,'ks',ks,'rs',rs)
    o=ps; kern=b[o:o+ks]; o+=((ks+ps-1)//ps)*ps
    rd=b[o:o+rs]; o+=((rs+ps-1)//ps)*ps
    sec=b[o:o+ss]; o+=((ss+ps-1)//ps)*ps
    # v2: recovery_dtbo after second if header_version>=1
    dtb=b[o:o+0]
    sha=hashlib.sha1()
    sha.update(kern); sha.update(struct.pack('<I',ks))
    sha.update(rd); sha.update(struct.pack('<I',rs))
    sha.update(sec); sha.update(struct.pack('<I',ss))
    sha.update(b''); sha.update(struct.pack('<I',0))
    sha.update(dtb); sha.update(struct.pack('<I',0))
    calc=sha.digest()
    stored=b[576:608]
    print('  stored',stored.hex()[:24],'calc',calc.hex()[:24],'match',stored==calc)
