import io
p='/private/tmp/mkpaclr82.py'
s=io.open(p,encoding='utf-8').read()
# 1) make the pgm milestone prints survive CONFIG_NO_KPRINTF_STRINGS
old="    line = '\\tkprintf(\"pgm: %s\\\\n\");\\n' % tag\n"
assert s.count(old)==1, s.count(old)
s=s.replace(old,"    line = '\\tprintf(\"pgm: %s\\\\n\");\\n' % tag\n",1)
anchor='(dst / "startup.c").write_text(ss)\n'
assert s.count(anchor)==1
add = r'''ss = ss.replace('\tkprintf("kernel_bootstrap: %s\\n", message);', '\tprintf("kernel_bootstrap: %s\\n", message);', 1)
ss = ss.replace('\tkprintf("kernel_bootstrap_thread: %s\\n", message);', '\tprintf("kernel_bootstrap_thread: %s\\n", message);', 1)
_ca = '\t\tcur->func(cur->arg);\n'
assert ss.count(_ca) == 1, ss.count(_ca)
ss = ss.replace(_ca, '\t\tprintf("SUBC %d FN %p\\n", (int)cur->subsystem, (void *)(uintptr_t)cur->func);\n\t\tcur->func(cur->arg);\n\t\tprintf("RETC %d FN %p\\n", (int)cur->subsystem, (void *)(uintptr_t)cur->func);\n', 1)
print("ufs66 stage tracing", ss.count("SUBC"))
'''
s=s.replace(anchor, add+anchor, 1)
io.open(p,'w',encoding='utf-8').write(s)
print('stage tracing added')
