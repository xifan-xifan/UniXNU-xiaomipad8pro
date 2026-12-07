import pathlib
src = pathlib.Path(r"tooling/native/paclr77-gic.frag").read_text().replace("\r\n", "\n")
old = "#define PIANO_GICD_ENGRP       (1u << 0)"
new = "#define PIANO_GICD_ENGRP       ((1u << 0) | (1u << 1))"
assert old in src
src = src.replace(old, new, 1)
pathlib.Path(r"tooling/native/paclr78-gic.frag").write_text(src.replace("\n", "\r\n"), newline="")
print("ok")
