import pathlib
src = pathlib.Path(r"tooling/native/paclr78-gic.frag").read_text().replace("\r\n", "\n")
old = """	uint32_t bit = 1u << (PIANO_TIMER_INTID - 16u);"""
new = """	/* GICR_*0 registers cover INTIDs 0..31, so the bit index is the INTID
	 * itself (PPI 27 is 0x08000000, not 1 << 11).
	 */
	uint32_t bit = 1u << PIANO_TIMER_INTID;"""
assert old in src
src = src.replace(old, new, 1)
pathlib.Path(r"tooling/native/paclr79-gic.frag").write_text(src.replace("\n", "\r\n"), newline="")
print("ok")
