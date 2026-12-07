import pathlib
s = pathlib.Path('/private/tmp/paclr81-build.py').read_text()
s = s.replace('/private/tmp/piano-paclr81', '/private/tmp/piano-paclr83')
s = s.replace('/private/tmp/paclr81', '/private/tmp/paclr83')
s = s.replace("'paclr81 gic patch'", "'paclr83 gic patch'")

inject = r'''
# ---- ufs83: printf milestones and bootstrap/stage tracing (kprintf is compiled out) ----
ss = (dst / "startup.c").read_text()
def _mark(anchor, tag, before=False):
    global ss
    assert ss.count(anchor) == 1, (tag, ss.count(anchor))
    line = '\tprintf("pgm: %s\\n");\n' % tag
    ss = ss.replace(anchor, (line + anchor) if before else (anchor + line), 1)
_mark("\t(void) spllo();         /* Allow interruptions */\n", "spllo")
_mark("\tinitialize_screen(NULL, kPEAcquireScreen);\n", "initialize_screen", before=True)
_mark("\tpiano_dbg_kv(0x4a, 0x4a00);   /* probe43: initialize_screen returned */\n", "initialize_screen done")
_mark("\tvm_commpage_text_init();\n", "commpage done")
_mark("\tmac_policy_initmach();\n", "mac_policy done")
_mark("\ttrust_cache_runtime_init();\n", "trust_cache_runtime done")
_mark("\tload_static_trust_cache();\n", "trust_cache loaded")
_mark("\tkernel_startup_initialize_upto(STARTUP_SUB_LOCKDOWN);\n", "sub_lockdown done")
_mark("\tOSKextRemoveKextBootstrap();\n", "kext bootstrap removed")
_mark("\tmachine_lockdown();\n", "machine_lockdown done")
_mark("\tPE_lockdown_iokit();\n", "PE_lockdown_iokit done")
_mark("\tbsd_init();\n", "entering bsd_init", before=True)
ss = ss.replace('\tkprintf("kernel_bootstrap: %s\\n", message);', '\tprintf("kernel_bootstrap: %s\\n", message);')
ss = ss.replace('\tkprintf("kernel_bootstrap_thread: %s\\n", message);', '\tprintf("kernel_bootstrap_thread: %s\\n", message);')
_ca = '\t\tpiano_dbg_kv(0x20, (uint64_t)cur->subsystem);   /* piano 0083: last entry */\n'
assert ss.count(_ca) >= 1, ss.count(_ca)
ss = ss.replace(_ca, '\t\tprintf("SUBC %d FN %p\\n", (int)cur->subsystem, (void *)(uintptr_t)cur->func);\n' + _ca)
_cb = '\t\tpiano_dbg_kv(0x23, (uint64_t)(uintptr_t)cur->func);   /* 0086: entry returned */\n'
assert ss.count(_cb) >= 1, ss.count(_cb)
ss = ss.replace(_cb, _cb + '\t\tprintf("RETC %d FN %p\\n", (int)cur->subsystem, (void *)(uintptr_t)cur->func);\n')
(dst / "startup.c").write_text(ss)
print("ufs83 milestones", ss.count('pgm: '), "stage", ss.count('SUBC'))

objs = [build("/iokit/bsddev/IOKitBSDInit.cpp")
'''
anchor = 'objs = [build("/iokit/bsddev/IOKitBSDInit.cpp")'
assert s.count(anchor) == 1
s = s.replace(anchor, inject, 1)
s = s.replace("build('/bsd/pthread/pthread_shims.c')]", "build('/bsd/pthread/pthread_shims.c'), build('/osfmk/kern/startup.c')]", 1)
pathlib.Path('/private/tmp/paclr83-build.py').write_text(s)
print('wrote paclr83-build.py', len(s))

