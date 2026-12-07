b=open('out/no-demura-control/reader.img','rb').read()
for s in (b'config: volume', b'UNIXNURAMDISK', b'piano-uefi', b'RAM payload', b'no entry argument HOB'):
    print(s, b.find(s))
