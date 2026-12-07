import pathlib
src = pathlib.Path("/private/tmp/mkpaclr107.py").read_text()
src = src.replace("/private/tmp/piano-paclr107", "/private/tmp/piano-paclr108")
src = src.replace("piano-ufs107.kc", "piano-ufs108.kc")
lines = src.split("\n")
idx = [i for i, l in enumerate(lines) if "spin ticker run thread=%p" in l]
assert len(idx) == 1, idx
code = "\t{ extern void piano_gicv3_init(void); piano_gicv3_init(); __asm__ volatile(\"msr daifclr, #3\"); }"
lines.insert(idx[0] + 1, code)
src = "\n".join(lines)
src = src.replace("ufs107 unmask irq in ticker", "ufs108 per-cpu gic in ticker")
pathlib.Path("/private/tmp/mkpaclr108.py").write_text(src)
print("wrote mkpaclr108.py")
