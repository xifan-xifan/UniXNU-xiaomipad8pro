import io
p='/private/tmp/mkpaclr82.py'
s=io.open(p,encoding='utf-8').read()
anchor='(dst / "startup.c").write_text(ss)\n'
assert s.count(anchor)==1, s.count(anchor)
add = r'''ss = 'extern void piano_dbg_hex(const char *tag, uint64_t v);\n' + ss
def _bc(anchor2, tag, before=False):
    global ss
    assert ss.count(anchor2) == 1, (tag, ss.count(anchor2))
    line = '\tpiano_dbg_hex("%s", 0x%s);\n' % (tag, tag)
    ss = ss.replace(anchor2, (line + anchor2) if before else (anchor2 + line), 1)
_bc('\tprintf("%s\\n", version); /* log kernel version */', 'B0', before=True)
_bc('\tkernel_bootstrap_log("console_init");', 'C0', before=True)
_bc('\tconsole_init();', 'C1')
_bc('\tkernel_bootstrap_log("stackshot_init");', 'S0', before=True)
_bc('\tstackshot_init();', 'S1')
_bc('\tkernel_bootstrap_log("mac_policy_init");', 'M0', before=True)
_bc('\tmac_policy_init();', 'M1')
_bc('\tkernel_startup_initialize_upto(STARTUP_SUB_MACH_IPC);', 'K0', before=True)
_bc('\tkernel_startup_initialize_upto(STARTUP_SUB_MACH_IPC);', 'K1')
_bc('\tPMAP_ACTIVATE_KERNEL(boot_cpu_id);', 'P1')
_bc('\tmapping_free_prime();', 'P2')
_bc('\tmachine_init();', 'P3')
_bc('\tclock_init();', 'P4')
_bc('\ttask_init();', 'P6')
_bc('\tthread_init();', 'P7')
_bc('\tkernel_bootstrap_log("load_context - done");', 'P8', before=True)
print("ufs63 breadcrumbs", ss.count('piano_dbg_hex("'))
'''
s=s.replace(anchor, add+anchor, 1)
io.open(p,'w',encoding='utf-8').write(s)
print('mkpaclr82 patched')
