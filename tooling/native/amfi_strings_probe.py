import sys
sys.path.insert(0,"/private/tmp/kc-preflight/scripts")
import fileset_kc
kc=fileset_kc.Kernelcache(open("/private/tmp/kc-base53.kc","rb").read())
d=kc.data
for va in (0xfffffff0076430e0, 0xfffffff007643200):
    off=kc.file_offset(va,160)
    print(hex(va), d[off:off+160])
