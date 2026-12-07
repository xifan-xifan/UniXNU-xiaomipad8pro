import io
p='/private/tmp/mkpaclr82.py'
s=io.open(p,encoding='utf-8').read()
old = "ss = 'extern void piano_dbg_hex(const char *tag, uint64_t v);\\n' + ss\n"
assert s.count(old)==1, s.count(old)
new = ("_dkv = 'extern void piano_dbg_kv(uint32_t code, uint64_t v);   /* probe40 */'\n"
       "assert ss.count(_dkv) == 1\n"
       "ss = ss.replace(_dkv, _dkv + '\\nextern void piano_dbg_hex(const char *tag, uint64_t v);', 1)\n")
s=s.replace(old,new,1)
io.open(p,'w',encoding='utf-8').write(s)
print('fixed decl placement')
