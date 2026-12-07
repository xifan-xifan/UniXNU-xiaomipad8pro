import pathlib
s = pathlib.Path('/private/tmp/paclr81-build.py').read_text()
s = s.replace('/private/tmp/piano-paclr81', '/private/tmp/piano-paclr90')
s = s.replace('/private/tmp/paclr81', '/private/tmp/paclr90')
s = s.replace("'paclr81 gic patch'", "'paclr90 gic patch'")

inject = r'''
# ---- ufs90: printf milestones + bootstrap-thread stage probes (no per-entry SUBC/RETC) ----
ss = (dst / "startup.c").read_text()
def _mark(anchor, tag, before=False):
    global ss
    assert ss.count(anchor) == 1, (tag, ss.count(anchor))
    line = '\tprintf("pgm: %s\\n");\n' % tag
    ss = ss.replace(anchor, (line + anchor) if before else (anchor + line), 1)
ss = ss.replace("\t(void) spllo();         /* Allow interruptions */\n", "\textern void piano_pstore_raw(const char *, int);\n\textern void piano_pstore_hex(const char *, unsigned long long);\n\tunsigned long long _h;\n\tpiano_pstore_raw(\"R:preS\\n\", 7);\n\t__asm__ volatile(\"mrs %0, icc_hppir1_el1\" : \"=r\"(_h)); piano_pstore_hex(\"HPPIR1\", _h);\n\t__asm__ volatile(\"mrs %0, icc_pmr_el1\" : \"=r\"(_h)); piano_pstore_hex(\"PMR\", _h);\n\t__asm__ volatile(\"mrs %0, icc_igrpen1_el1\" : \"=r\"(_h)); piano_pstore_hex(\"IGRPEN1\", _h);\n\t__asm__ volatile(\"mrs %0, daif\" : \"=r\"(_h)); piano_pstore_hex(\"DAIF\", _h);\n\t__asm__ volatile(\"mrs %0, cntv_ctl_el0\" : \"=r\"(_h)); piano_pstore_hex(\"CNTVCTL\", _h);\n\t_h |= 2; __asm__ volatile(\"msr cntv_ctl_el0, %0\" :: \"r\"(_h));\n\t__asm__ volatile(\"mrs %0, icc_hppir1_el1\" : \"=r\"(_h)); piano_pstore_hex(\"HPPIR1b\", _h);\n\t(void) spllo();\n\tpiano_pstore_raw(\"R:postS\\n\", 8);\n", 1)
_sc = (dst / "serial_console.c").read_text()
_anchor = "void console_pstore_init(void);\n"
assert _sc.count(_anchor) == 1
_sc = _sc.replace(_anchor, "void piano_pstore_raw(const char *s, int n) { console_pstore_put(s, n); }\nvoid piano_pstore_hex(const char *tag, unsigned long long v) { char b[48]; int n = 0; while (*tag) { b[n++] = *tag++; } b[n++] = 0x3a; for (int i = 60; i >= 0; i -= 4) { int d = (int)((v >> i) & 0xf); b[n++] = (char)(d < 10 ? 0x30 + d : 0x61 + d - 10); } b[n++] = 0x0a; console_pstore_put(b, n); }\n" + _anchor, 1)
(dst / "serial_console.c").write_text(_sc)
_mark("\tinitialize_screen(NULL, kPEAcquireScreen);\n", "initialize_screen", before=True)
_mark("\tpiano_dbg_kv(0x4a, 0x4a00);   /* probe43: initialize_screen returned */\n", "initialize_screen done")
_mark("\tvm_commpage_text_init();\n", "commpage done")
_mark("\tmac_policy_initmach();\n", "mac_policy done")
_mark("\ttrust_cache_runtime_init();\n", "trust_cache_runtime done")
_mark("\tload_static_trust_cache();\n", "trust_cache loaded")
_mark("\tOSKextRemoveKextBootstrap();\n", "kext bootstrap removed")
_mark("\tmachine_lockdown();\n", "machine_lockdown done")
_mark("\tPE_lockdown_iokit();\n", "PE_lockdown_iokit done")
_mark("\tbsd_init();\n", "entering bsd_init", before=True)

def _surround(anchor, tag):
    global ss
    assert ss.count(anchor) == 1, (tag, ss.count(anchor))
    ss = ss.replace(anchor, '\tprintf("tB %s in\\n");\n' % tag + anchor + '\tprintf("tB %s out\\n");\n' % tag, 1)

for _sub in ("THREAD_CALL", "SYSCTL", "EARLY_BOOT", "LOCKDOWN"):
    _surround("\tkernel_startup_initialize_upto(STARTUP_SUB_%s);\n" % _sub, _sub)

def _log2printf(tag):
    global ss
    old = 'kernel_bootstrap_thread_log("%s");' % tag
    assert ss.count(old) == 1, (tag, ss.count(old))
    ss = ss.replace(old, 'printf("tB %s\\n");' % tag, 1)

for _tag in ("idle_thread_create", "sched_startup", "thread_daemon_init", "thread_bind",
             "mapping_adjust", "clock_service_create"):
    _log2printf(_tag)
_surround("\tPE_init_iokit();\n", "PE_init_iokit")
_mark("\tdevice_service_create();\n", "device_service_create", before=True)
_mark("\tphys_carveout_init();\n", "phys_carveout_init", before=True)
_mark("\tpiano_dbg_kv(0x48, 0x4800);   /* probe43: kernel_bootstrap_thread entry */\n", "tB entry")
ss = ss.replace('\tkprintf("kernel_bootstrap: %s\\n", message);', '\tprintf("kernel_bootstrap: %s\\n", message);')
ss = ss.replace('\tkprintf("kernel_bootstrap_thread: %s\\n", message);', '\tprintf("kernel_bootstrap_thread: %s\\n", message);')
_e = "\tprintf(\"tB EARLY_BOOT out\\n\");\n"
assert ss.count(_e) == 1, ss.count(_e)
ss = ss.replace(_e, "\textern bool disableConsoleOutput;\n\tdisableConsoleOutput = TRUE;\n\tpiano_pstore_raw(\"R:eout\\n\", 7);\n" + _e + "\tpiano_pstore_raw(\"R:eout2\\n\", 8);\n", 1)
_en = "\tpiano_pstore_raw(\"R:entry\\n\", 8);\n"
assert ss.count(_en) == 0
_en = "\tpiano_dbg_kv(0x48, 0x4800);   /* probe43: kernel_bootstrap_thread entry */\n"
assert ss.count(_en) == 1
ss = ss.replace(_en, "\textern void piano_pstore_raw(const char *, int);\n" + _en + "\tpiano_pstore_raw(\"R:entry\\n\", 8);\n", 1)
(dst / "startup.c").write_text(ss)
print("ufs90 ordered raw probes installed")
print("ufs90 milestones", ss.count('pgm: '), "thread probes", ss.count('tB '))

objs = [build("/iokit/bsddev/IOKitBSDInit.cpp")
'''
anchor = 'objs = [build("/iokit/bsddev/IOKitBSDInit.cpp")'
assert s.count(anchor) == 1
s = s.replace(anchor, inject, 1)
s = s.replace("build('/bsd/pthread/pthread_shims.c')]", "build('/bsd/pthread/pthread_shims.c'), build('/osfmk/kern/startup.c')]", 1)
pathlib.Path('/private/tmp/paclr90-build.py').write_text(s)
print('wrote paclr90-build.py', len(s))








