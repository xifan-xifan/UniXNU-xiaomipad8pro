import pathlib
src = pathlib.Path("/private/tmp/paclr100-build.py").read_text()
src = src.replace("/private/tmp/piano-paclr100", "/private/tmp/piano-paclr101")
src = src.replace("piano-ufs100.kc", "piano-ufs101.kc")
start = src.index('_mb = (root / "src/security/mac_base.c").read_text()')
end = src.index('print("ufs100 policy initbsd probes installed")') + len('print("ufs100 policy initbsd probes installed")')
patch = r'''_mb = (root / "src/security/mac_base.c").read_text()
_anchor = "void\nmac_policy_initbsd(void)\n{"
assert _mb.count(_anchor) == 1
_mb = _mb.replace(_anchor,
 "static struct mac_policy_conf *mac101_deferred[16];\n"
 "static int mac101_deferred_count;\n"
 "\n"
 "static void\n"
 "mac101_initbsd_thread(void *param, wait_result_t wr)\n"
 "{\n"
 "\tstruct mac_policy_conf *mpc = (struct mac_policy_conf *)param;\n"
 "\tprintf(\"mac101: initbsd %s thread run thread=%p\\n\", mpc->mpc_name, (void *)current_thread());\n"
 "\t(*(mpc->mpc_ops->mpo_policy_initbsd))(mpc);\n"
 "\tprintf(\"mac101: initbsd %s thread done thread=%p\\n\", mpc->mpc_name, (void *)current_thread());\n"
 "}\n"
 "\n" + _anchor, 1)
_old_mb = "\t\t\t(*(mpc->mpc_ops->mpo_policy_initbsd))(mpc);\n"
assert _mb.count(_old_mb) == 1, _mb.count(_old_mb)
_mb = _mb.replace(_old_mb,
 "\t\t\tprintf(\"mac101: initbsd %s thread=%p\\n\", mpc->mpc_name, (void *) current_thread());\n"
 "\t\t\tif (strcmp(mpc->mpc_name, \"AMFI\") == 0) {\n"
 "\t\t\t\tif (mac101_deferred_count < 16) {\n"
 "\t\t\t\t\tmac101_deferred[mac101_deferred_count++] = mpc;\n"
 "\t\t\t\t}\n"
 "\t\t\t\tprintf(\"mac101: defer initbsd %s\\n\", mpc->mpc_name);\n"
 "\t\t\t} else {\n"
 "\t\t\t\t(*(mpc->mpc_ops->mpo_policy_initbsd))(mpc);\n"
 "\t\t\t\tprintf(\"mac101: initbsd %s returned\\n\", mpc->mpc_name);\n"
 "\t\t\t}\n", 1)
_tail = "\tmac_policy_release_exclusive();\n}\n\n/*\n * After a policy has been loaded"
assert _mb.count(_tail) == 1
_mb = _mb.replace(_tail,
 "\tmac_policy_release_exclusive();\n"
 "\t{\n"
 "\t\tint _i;\n"
 "\t\tfor (_i = 0; _i < mac101_deferred_count; _i++) {\n"
 "\t\t\tthread_t _th = NULL;\n"
 "\t\t\tkern_return_t _kr = kernel_thread_start(mac101_initbsd_thread, mac101_deferred[_i], &_th);\n"
 "\t\t\tprintf(\"mac101: spawn %s kr=%d\\n\", mac101_deferred[_i]->mpc_name, _kr);\n"
 "\t\t\tif (_th != NULL) thread_deallocate(_th);\n"
 "\t\t}\n"
 "\t\tmac101_deferred_count = 0;\n"
 "\t}\n"
 "}\n\n/*\n * After a policy has been loaded", 1)
_want = "#include <kern/sched_prim.h>\n"
assert _mb.count(_want) == 1
if "#include <kern/thread.h>" not in _mb:
    _mb = _mb.replace(_want, _want + "#include <kern/thread.h>\n", 1)
(dst / "mac_base.c").write_text(_mb)
print("ufs101 defer AMFI initbsd installed")'''
src = src[:start] + patch + src[end:]
pathlib.Path("/private/tmp/mkpaclr101.py").write_text(src)
print("wrote mkpaclr101.py")
