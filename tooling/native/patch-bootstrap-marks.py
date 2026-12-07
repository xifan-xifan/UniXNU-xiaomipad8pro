import io
p='/private/tmp/piano-k27-independent.zbovHflG/src/osfmk/kern/startup.c'
s=io.open(p,encoding='utf-8',errors='surrogateescape').read()
def ins_after(anchor, tag):
    global s
    assert s.count(anchor)==1, (anchor, s.count(anchor))
    s = s.replace(anchor, anchor + '\n\tpiano_dbg_hex("%s", 0x%s);'%(tag,tag))
def ins_before(anchor, tag):
    global s
    assert s.count(anchor)==1, (anchor, s.count(anchor))
    s = s.replace(anchor, '\tpiano_dbg_hex("%s", 0x%s);\n'%(tag,tag) + anchor)
ins_before('\tprintf("%s\\n", version); /* log kernel version */','B0')
ins_before('\tkernel_bootstrap_log("console_init");','C0')
ins_after('\tconsole_init();','C1')
ins_before('\tkernel_bootstrap_log("stackshot_init");','S0')
ins_after('\tstackshot_init();','S1')
ins_before('\tkernel_bootstrap_log("mac_policy_init");','M0')
ins_after('\tmac_policy_init();','M1')
ins_before('\tkernel_startup_initialize_upto(STARTUP_SUB_MACH_IPC);','K0')
ins_after('\tkernel_startup_initialize_upto(STARTUP_SUB_MACH_IPC);','K1')
ins_after('\tPMAP_ACTIVATE_KERNEL(boot_cpu_id);','P1')
ins_after('\tmapping_free_prime();','P2')
ins_after('\tmachine_init();','P3')
ins_after('\tclock_init();','P4')
ins_after('\tcode_signing_init();','P5')
ins_after('\ttask_init();','P6')
ins_after('\tthread_init();','P7')
ins_before('\tkernel_bootstrap_log("load_context - done");','P8')
io.open(p,'w',encoding='utf-8',errors='surrogateescape').write(s)
print('patched')
