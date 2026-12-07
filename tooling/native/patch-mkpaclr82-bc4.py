import io
p='/private/tmp/mkpaclr82.py'
s=io.open(p,encoding='utf-8').read()
old1 = "    line = '\\tpiano_dbg_hex(\"%s\", 0x%x);\\n' % (tag, val)\n"
assert s.count(old1)==1, s.count(old1)
new1 = "    line = '\\tkprintf(\"%s=%x\\\\n\", \"%s\", 0x%x);\\n' % (tag, tag, val)\n"
s=s.replace(old1,new1,1)
s=s.replace("print(\"ufs63 breadcrumbs\", ss.count('piano_dbg_hex(\"'))","print(\"ufs64 kprintf breadcrumbs\", ss.count('BC '))")
io.open(p,'w',encoding='utf-8').write(s)
print('switched to kprintf breadcrumbs')
