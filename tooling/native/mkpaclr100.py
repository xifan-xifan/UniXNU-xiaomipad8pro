import pathlib
src = pathlib.Path("/private/tmp/paclr99-build.py").read_text()
src = src.replace('/private/tmp/piano-paclr99', '/private/tmp/piano-paclr100')
src = src.replace('piano-ufs99.kc', 'piano-ufs100.kc')
marker = "objs = [build("
assert src.count(marker) == 1
patch = r'''_mb = (dst / "mac_base.c").read_text()
_old_mb = "\t\t\t(*(mpc->mpc_ops->mpo_policy_initbsd))(mpc);\n"
assert _mb.count(_old_mb) == 1, _mb.count(_old_mb)
_mb = _mb.replace(_old_mb,
 "\t\t\tprintf(\"mac100: initbsd %s enter thread=%p\\n\", mpc->mpc_name, (void *) current_thread());\n"
 "\t\t\t(*(mpc->mpc_ops->mpo_policy_initbsd))(mpc);\n"
 "\t\t\tprintf(\"mac100: initbsd %s exit thread=%p\\n\", mpc->mpc_name, (void *) current_thread());\n", 1)
(dst / "mac_base.c").write_text(_mb)
print("ufs100 policy initbsd probes installed")
'''
src = src.replace(marker, patch + marker, 1)
_src2 = src.replace("objs = [build(", "objs = [build('/security/mac_base.c'), build(", 1)
src = _src2
pathlib.Path("/private/tmp/paclr100-build.py").write_text(src)
print("wrote paclr100-build.py")
