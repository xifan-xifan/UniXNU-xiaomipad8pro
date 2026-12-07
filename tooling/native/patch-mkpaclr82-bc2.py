import io,re
p='/private/tmp/mkpaclr82.py'
s=io.open(p,encoding='utf-8').read()
start=s.index("ss = 'extern void piano_dbg_hex")
end=s.index("print(\"ufs63 breadcrumbs\"")
end=s.index("\n",end)+1
new = r'''ss = 'extern void piano_dbg_hex(const char *tag, uint64_t v);\n' + ss
def _bc(anchor2, tag, val, before=False):
    global ss
    assert ss.count(anchor2) == 1, (tag, ss.count(anchor2))
    line = '\tpiano_dbg_hex("%s", 0x%x);\n' % (tag, val)
    ss = ss.replace(anchor2, (line + anchor2) if before else (anchor2 + line), 1)
_bc('\tprintf("%s\\n", version); /* log kernel version */', 'B0', 0xb0, before=True)
_bc('\tkernel_bootstrap_log("console_init");', 'C0', 0xc0, before=True)
_bc('\tconsole_init();', 'C1', 0xc1)
_bc('\tkernel_bootstrap_log("stackshot_init");', 'S0', 0xd0, before=True)
_bc('\tstackshot_init();', 'S1', 0xd1)
_bc('\tkernel_bootstrap_log("mac_policy_init");', 'M0', 0xe0, before=True)
_bc('\tmac_policy_init();', 'M1', 0xe1)
_bc('\tkernel_startup_initialize_upto(STARTUP_SUB_MACH_IPC);', 'K0', 0xf0, before=True)
_bc('\tkernel_startup_initialize_upto(STARTUP_SUB_MACH_IPC);', 'K1', 0xf1)
_bc('\tPMAP_ACTIVATE_KERNEL(boot_cpu_id);', 'P1', 0x11)
_bc('\tmapping_free_prime();', 'P2', 0x12)
_bc('\tmachine_init();', 'P3', 0x13)
_bc('\tclock_init();', 'P4', 0x14)
_bc('\ttask_init();', 'P6', 0x16)
_bc('\tthread_init();', 'P7', 0x17)
_bc('\tkernel_bootstrap_log("load_context - done");', 'P8', 0x18, before=True)
print("ufs63 breadcrumbs", ss.count('piano_dbg_hex("'))
'''
s = s[:start] + new + s[end:]
io.open(p,'w',encoding='utf-8').write(s)
print('rewritten')
