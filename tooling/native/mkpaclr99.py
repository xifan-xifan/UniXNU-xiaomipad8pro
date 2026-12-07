import pathlib
src = pathlib.Path("/private/tmp/paclr98-build.py").read_text()
src = src.replace('/private/tmp/piano-paclr98', '/private/tmp/piano-paclr99')
src = src.replace('piano-ufs98.kc', 'piano-ufs99.kc')
marker = "objs = [build("
assert src.count(marker) == 1
patch = r'''_bd = (dst / "bsd_init.c").read_text()
_imports = "extern void piano_pstore_hex(const char *, unsigned long long);\n"
if _imports not in _bd:
    _seek = '#include <kern/startup.h>\n'
    assert _bd.count(_seek) == 1
    _bd = _bd.replace(_seek, _seek + _imports, 1)
_steps = [
 ("\tmac_policy_initbsd();\n", "\tmac_policy_initbsd();\n\tkprintf(\"bsd99: after mac_policy_initbsd thread=%p\\n\", (void *) current_thread());\n"),
 ("\tstruct pgrp *pgrp0 = pgrp_alloc(0, PGRP_REF_NONE);\n", "\tstruct pgrp *pgrp0 = pgrp_alloc(0, PGRP_REF_NONE);\n\tkprintf(\"bsd99: after session/pgrp alloc thread=%p\\n\", (void *) current_thread());\n"),
 ("\tproc_list_unlock();\n", "\tproc_list_unlock();\n\tkprintf(\"bsd99: after proc_list_unlock thread=%p\\n\", (void *) current_thread());\n"),
 ("\tproc_set_task(kernproc, kernel_task);\n", "\tproc_set_task(kernproc, kernel_task);\n\tkprintf(\"bsd99: after proc_set_task thread=%p\\n\", (void *) current_thread());\n"),
 ("\tproc_update_creds_onproc(kernproc, vfs_context0.vc_ucred);\n", "\tproc_update_creds_onproc(kernproc, vfs_context0.vc_ucred);\n\tkprintf(\"bsd99: after proc_update_creds thread=%p\\n\", (void *) current_thread());\n"),
]
for _o, _n in _steps:
    assert _bd.count(_o) == 1, (_o, _bd.count(_o))
    _bd = _bd.replace(_o, _n, 1)
(dst / "bsd_init.c").write_text(_bd)
print("ufs99 bsd_init thread probes installed")
_iso2 = (dst / "IOService.cpp").read_text()
_cfg = "\tif (this == gIOResources) IOLog(\"piano:cfg enter\\n\");\n"
assert _iso2.count(_cfg) == 1
_iso2 = _iso2.replace(_cfg, "\tif (this == gIOResources) IOLog(\"piano:cfg enter thread=%p\\n\", (void *) current_thread());\n", 1)
(dst / "IOService.cpp").write_text(_iso2)
print("ufs99 match thread probe installed")

'''
src = src.replace(marker, patch + marker, 1)
pathlib.Path("/private/tmp/paclr99-build.py").write_text(src)
print("wrote paclr99-build.py")
