import io
p='/private/tmp/paclr82-build.py'
s=io.open(p,encoding='utf-8').read()
n_k=0
old_mark = "    line = '\\tkprintf(\"pgm: %s\\\\n\");\\n' % tag\n"
if s.count(old_mark)==1:
    s=s.replace(old_mark, "    line = '\\tprintf(\"pgm: %s\\\\n\");\\n' % tag\n",1); n_k+=1
for a,b in [
 ("\\tkprintf(\"kernel_bootstrap: %s\\\\n\", message);","\\tprintf(\"kernel_bootstrap: %s\\\\n\", message);"),
 ("\\tkprintf(\"kernel_bootstrap_thread: %s\\\\n\", message);","\\tprintf(\"kernel_bootstrap_thread: %s\\\\n\", message);")]:
    if s.count(a)==1:
        s=s.replace(a,b,1); n_k+=1
anchor='(dst / "startup.c").write_text(ss)\n'
assert s.count(anchor)==1
add = ("_ca = '\\t\\tpiano_dbg_kv(0x20, (uint64_t)cur->subsystem);   /* piano 0083: last entry */\\n'\n"
       "assert ss.count(_ca) == 1, ss.count(_ca)\n"
       "ss = ss.replace(_ca, '\\t\\tprintf(\"SUBC %d FN %p\\\\n\", (int)cur->subsystem, (void *)(uintptr_t)cur->func);\\n' + _ca, 1)\n"
       "_cb = '\\t\\tpiano_dbg_kv(0x23, (uint64_t)(uintptr_t)cur->func);   /* 0086: entry returned */\\n'\n"
       "assert ss.count(_cb) == 1, ss.count(_cb)\n"
       "ss = ss.replace(_cb, _cb + '\\t\\tprintf(\"RETC %d FN %p\\\\n\", (int)cur->subsystem, (void *)(uintptr_t)cur->func);\\n', 1)\n"
       "print('stage trace applied', ss.count('SUBC'))\n")
s=s.replace(anchor, add+anchor, 1)
io.open(p,'w',encoding='utf-8').write(s)
print('patched paclr82-build.py, kprintf->printf:', n_k)
