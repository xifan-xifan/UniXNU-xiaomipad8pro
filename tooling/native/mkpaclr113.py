import pathlib
src = pathlib.Path("/private/tmp/mkpaclr112.py").read_text()
src = src.replace("/private/tmp/piano-paclr112", "/private/tmp/piano-paclr113")
src = src.replace("piano-ufs112.kc", "piano-ufs113.kc")
# the GICR window only holds eight frames; frame 8 read hung the CPU at 0x16280000
assert src.count("ml_io_map(PIANO_GICR_PHYS, 0x800000)") == 1
src = src.replace("ml_io_map(PIANO_GICR_PHYS, 0x800000)", "ml_io_map(PIANO_GICR_PHYS, 0x200000)")
assert src.count("_f < 32;") == 2
src = src.replace("_f < 32;", "_f < 8;")
src = src.replace("ufs112 sweep all redistributors for ppi27", "ufs113 sweep eight redistributor frames only")
pathlib.Path("/private/tmp/mkpaclr113.py").write_text(src)
print("wrote mkpaclr113.py", len(src))
