import io
p='/private/tmp/mkpaclr82.py'
s=io.open(p,encoding='utf-8').read()
old1 = "    line = '\\tkprintf(\"' + tag + '=%x\\\\n\", 0x{:x});\\n'.format(val)\n"
assert s.count(old1)==1, s.count(old1)
new1 = "    line = '\\tprintf(\"' + tag + '=%x\\\\n\", 0x{:x});\\n'.format(val)\n"
s=s.replace(old1,new1,1)
io.open(p,'w',encoding='utf-8').write(s)
print('switched to printf')
