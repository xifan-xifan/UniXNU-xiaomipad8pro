import pathlib
s = pathlib.Path('/private/tmp/paclr91-build.py').read_text()
s = s.replace('/private/tmp/piano-paclr91', '/private/tmp/piano-paclr92')
s = s.replace('/private/tmp/paclr91', '/private/tmp/paclr92')
s = s.replace("'paclr91 gic patch'", "'paclr92 gic patch'")
step = r'''
_s4 = (dst / "startup.c").read_text()
def _wrap4(anchor, tag):
    global _s4
    assert _s4.count(anchor) == 1, (tag, _s4.count(anchor))
    a = "\tpiano_pstore_raw(\"R:%s in\\n\", %d);\n" % (tag, len(tag) + 6)
    b = "\tpiano_pstore_raw(\"R:%s out\\n\", %d);\n" % (tag, len(tag) + 7)
    _s4 = _s4.replace(anchor, a + anchor + b, 1)
_wrap4("\tvm_set_restrictions(machine_info.max_cpus);\n", "vmr")
_wrap4("\tkperf_init_early();\n", "kperf")
_wrap4("\tbsd_init();\n", "bsd")
(dst / "startup.c").write_text(_s4)
print("ufs92 post-lockdown probes installed")
'''
anchor2 = 'print("ufs91 mask-before-spllo installed")\n'
assert s.count(anchor2) == 1, s.count(anchor2)
s = s.replace(anchor2, anchor2 + step, 1)
pathlib.Path('/private/tmp/paclr92-build.py').write_text(s)
print('wrote paclr92-build.py', len(s))
