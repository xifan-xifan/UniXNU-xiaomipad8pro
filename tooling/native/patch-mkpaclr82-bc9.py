import io
p='/private/tmp/mkpaclr82.py'
s=io.open(p,encoding='utf-8').read()
old = """_ca = '\\t\\tcur->func(cur->arg);\\n'
assert ss.count(_ca) == 1, ss.count(_ca)
ss = ss.replace(_ca, '\\t\\tprintf("SUBC %d FN %p\\\\n", (int)cur->subsystem, (void *)(uintptr_t)cur->func);\\n\\t\\tcur->func(cur->arg);\\n\\t\\tprintf("RETC %d FN %p\\\\n", (int)cur->subsystem, (void *)(uintptr_t)cur->func);\\n', 1)
"""
assert s.count(old)==1, s.count(old)
new = """_ca = '\\t\\tstartup_phase = cur->subsystem - 1;\\n'
assert ss.count(_ca) == 1, ss.count(_ca)
ss = ss.replace(_ca, '\\t\\tprintf("SUBC %d FN %p\\\\n", (int)cur->subsystem, (void *)(uintptr_t)cur->func);\\n' + _ca, 1)
_cb = '\\t\\tstartup_entry_cur = ++cur;\\n'
assert ss.count(_cb) == 1, ss.count(_cb)
ss = ss.replace(_cb, _cb + '\\t\\tprintf("RETC %d\\\\n", (int)(startup_entry_cur[-1].subsystem));\\n', 1)
"""
s=s.replace(old,new,1)
io.open(p,'w',encoding='utf-8').write(s)
print('fixed entry tracing anchors')
