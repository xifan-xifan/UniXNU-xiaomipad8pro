import pathlib
src = pathlib.Path("/private/tmp/mkpaclr111.py").read_text()
src = src.replace("/private/tmp/piano-paclr111", "/private/tmp/piano-paclr112")
src = src.replace("piano-ufs111.kc", "piano-ufs112.kc")
# map the full redistributor window and publish the mapping to the ticker
assert src.count("ml_io_map(PIANO_GICR_PHYS, 0x200000)") == 1
src = src.replace("ml_io_map(PIANO_GICR_PHYS, 0x200000)", "ml_io_map(PIANO_GICR_PHYS, 0x800000)")
assert src.count("static volatile uint8_t *piano_gic_rd;") == 1
src = src.replace("static volatile uint8_t *piano_gic_rd;", "static volatile uint8_t *piano_gic_rd;\nvolatile uint8_t *piano_gic_all_rd;")
assert src.count("\tif (gicd == NULL || gicr == NULL) {") == 1
src = src.replace("\tif (gicd == NULL || gicr == NULL) {", "\tpiano_gic_all_rd = gicr;\n\tif (gicd == NULL || gicr == NULL) {")
lines = src.split("\n")
start = [i for i, l in enumerate(lines) if 'uint64_t _cfrq; __asm__ volatile("mrs %0, cntfrq_el0"' in l]
assert len(start) == 1, start
end = [i for i, l in enumerate(lines) if 'piano_gicv3_init(); __asm__ volatile("msr daifclr, #3")' in l]
assert len(end) == 1 and end[0] > start[0], end
block = r'''	{ extern void piano_gicv3_init(void); extern volatile uint8_t *piano_gic_all_rd;
	  uint64_t _cfrq; volatile uint8_t *_g; uint32_t _b27 = 1u << 27;
	  piano_gicv3_init();
	  __asm__ volatile("msr daifclr, #3");
	  __builtin_arm_wsr64("S3_0_C12_C12_7", 1);
	  __builtin_arm_wsr64("S3_0_C4_C6_0", 0xff);
	  __asm__ volatile("mrs %0, cntfrq_el0" : "=r"(_cfrq));
	  _g = piano_gic_all_rd;
	  if (_g == NULL) { printf("piano-reset: s112 sweep no map\\n"); }
	  else { for (uint32_t _f = 0; _f < 32; _f++) {
	      volatile uint8_t *_ff = _g + (uint64_t)_f * 0x40000ULL; uint32_t _tl = *(volatile uint32_t *)(_ff + 8);
	      if (_tl == 0xffffffffu) { printf("piano-reset: s112 sweep end %u\\n", _f); break; }
	      { uint32_t _wk = *(volatile uint32_t *)(_ff + 0x14); *(volatile uint32_t *)(_ff + 0x14) = _wk & ~2u; }
	      __builtin_arm_dmb(0xb);
	      *(volatile uint32_t *)(_ff + 0x10080) |= _b27;
	      *(volatile uint8_t *)(_ff + 0x10400 + 27) = 0xa0;
	      *(volatile uint32_t *)(_ff + 0x10100) |= _b27;
	      printf("piano-reset: s112 fr %u typer %x en %x\\n", _f, _tl, *(volatile uint32_t *)(_ff + 0x10100));
	    } }
	  __builtin_arm_wsr64("CNTV_TVAL_EL0", _cfrq / 16);
	  __builtin_arm_wsr64("CNTV_CTL_EL0", 1);
	  __builtin_arm_isb(ISB_SY);
	  for (int _i = 0; _i < 20; _i++) { uint64_t _w; clock_interval_to_deadline(10, 1000000, &_w); while (mach_absolute_time() < _w) { }
	    if ((_i % 5) == 4 && _g != NULL) { uint32_t _f;
	      printf("piano-reset: s112[%d] hppir1 %llx ctl %llx\\n", _i, __builtin_arm_rsr64("S3_0_C12_C12_2"), __builtin_arm_rsr64("CNTV_CTL_EL0"));
	      for (_f = 0; _f < 32; _f++) { volatile uint8_t *_ff = _g + (uint64_t)_f * 0x40000ULL; uint32_t _tl = *(volatile uint32_t *)(_ff + 8); uint32_t _pnd;
	        if (_tl == 0xffffffffu) break; _pnd = *(volatile uint32_t *)(_ff + 0x10200);
	        if (_pnd) printf("piano-reset: s112 pnd fr %u %x\\n", _f, _pnd); } } }
	}'''
lines[start[0]:end[0] + 1] = block.split("\n")
src = "\n".join(lines)
src = src.replace("ufs111 long sample after tval", "ufs112 sweep all redistributors for ppi27")
pathlib.Path("/private/tmp/mkpaclr112.py").write_text(src)
print("wrote mkpaclr112.py", len(src))
