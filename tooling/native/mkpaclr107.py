import pathlib
src = pathlib.Path("/private/tmp/mkpaclr106.py").read_text()
src = src.replace("/private/tmp/piano-paclr106", "/private/tmp/piano-paclr107")
src = src.replace("piano-ufs106.kc", "piano-ufs107.kc")
lines = src.split("\n")
idx = [i for i, l in enumerate(lines) if "spin ticker run thread=%p" in l]
assert len(idx) == 1, idx
code = "\t{ uint64_t _d0 = 0; __asm__ volatile(\"mrs %0, daif\" : \"=r\"(_d0)); printf(\"piano-reset: daif before %llx\\\\n\", _d0); __asm__ volatile(\"msr daifclr, #2\"); __asm__ volatile(\"mrs %0, daif\" : \"=r\"(_d0)); printf(\"piano-reset: daif after %llx\\\\n\", _d0); }"
lines.insert(idx[0] + 1, code)
src = "\n".join(lines)
src = src.replace("ufs106 gic timer irq installed", "ufs107 unmask irq in ticker")
pathlib.Path("/private/tmp/mkpaclr107.py").write_text(src)
print("wrote mkpaclr107.py", len(src))
