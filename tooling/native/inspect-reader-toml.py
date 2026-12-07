b=open('out/no-demura-control/reader.img','rb').read()
i=b.find(b'timeout = 60')
seg=b[i-1200:i+1500]
print(''.join(chr(c) if 32<=c<127 or c in (10,13,9) else '.' for c in seg))
