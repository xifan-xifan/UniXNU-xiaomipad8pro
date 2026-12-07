import pathlib
p = pathlib.Path("/private/tmp/paclr100-build.py")
s = p.read_text()
old = '_mb = (dst / "mac_base.c").read_text()'
assert s.count(old) == 1
s = s.replace(old, '_mb = (root / "src/security/mac_base.c").read_text()', 1)
p.write_text(s)
print("fixed source path")
