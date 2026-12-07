import pathlib
base = pathlib.Path("/private/tmp/mkpaclr230.py").read_text()
head_end = base.index("objs = [build(")
pre = base[:head_end].replace("/private/tmp/piano-paclr230", "/private/tmp/piano-paclr233")
cut = pre.index("# paclr230:")
pre = pre[:cut]
tail = base[head_end:]
helper = pathlib.Path("/private/tmp/probe231-helper.c").read_text()
probe = pathlib.Path("/private/tmp/probe233-body.c").read_text()
tmpl = """# paclr233: prove the spllo checkpoint executes and encode DAIF/ISTATUS in the reset delay.
_s = (_d / "startup.c").read_text()
_helper = @@HELPER@@
_anchor = "kernel_bootstrap(void)" + chr(10) + "{"
_p = _s.index(_anchor)
_b = _s.rindex(chr(10) + "void", 0, _p)
_s = _s[:_b] + chr(10) + _helper + _s[_b:]
_sa = "kernel_bootstrap(void)" + chr(10) + "{" + chr(10)
assert _s.count(_sa) == 1, _s.count(_sa)
_s = _s.replace(_sa, _sa + @@PROBE@@, 1)
assert "smc #0" in _s
(_d / "startup.c").write_text(_s)
print("paclr233 spllo-state probe: masked=20s unmasked+istatus=12s unmasked=6s")

"""
patch = tmpl.replace("@@HELPER@@", repr(helper)).replace("@@PROBE@@", repr(probe))
pathlib.Path("/private/tmp/mkpaclr233.py").write_text(pre + patch + tail)
print("ok", len(pre + patch + tail))




