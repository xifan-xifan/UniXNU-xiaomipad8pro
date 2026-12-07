import io
p='/private/tmp/mkpaclr82.py'
s=io.open(p,encoding='utf-8').read()
i=s.index("_ca = '\\t\\tstartup_phase")
j=s.index("print(\"ufs66 stage tracing\"")
new = """_ca = '\\t\\tpiano_dbg_kv(0x20, (uint64_t)cur->subsystem);   /* piano 0083: last entry */\\n'
assert ss.count(_ca) == 1, ss.count(_ca)
ss = ss.replace(_ca, '\\t\\tprintf("SUBC %d FN %p\\\\n", (int)cur->subsystem, (void *)(uintptr_t)cur->func);\\n' + _ca, 1)
_cb = '\\t\\tpiano_dbg_kv(0x23, (uint64_t)(uintptr_t)cur->func);   /* 0086: entry returned */\\n'
assert ss.count(_cb) == 1, ss.count(_cb)
ss = ss.replace(_cb, _cb + '\\t\\tprintf("RETC %d FN %p\\\\n", (int)cur->subsystem, (void *)(uintptr_t)cur->func);\\n', 1)
ss = ss.replace('\\t\\t\\tprintf("RETC %d\\\\n", (int)(startup_entry_cur[-1].subsystem));\\n', '', 1)
print("ufs66 stage tracing", ss.count("SUBC"))
'''
s = s[:i] + new + s[j+len('print("ufs66 stage tracing", ss.count("SUBC"))'):]
io.open(p,'w',encoding='utf-8').write(s)
print('rewrote tracing block')
