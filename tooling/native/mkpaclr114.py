import pathlib
src = pathlib.Path("/private/tmp/mkpaclr113.py").read_text()
src = src.replace("/private/tmp/piano-paclr113", "/private/tmp/piano-paclr114")
src = src.replace("piano-ufs113.kc", "piano-ufs114.kc")
assert src.count('msr daifclr, #3') == 1
src = src.replace('msr daifclr, #3', 'msr daifset, #3')
lines = src.split("\n")
start = [i for i, l in enumerate(lines) if 'extern void piano_gicv3_init(void); extern volatile uint8_t *piano_gic_all_rd;' in l]
assert len(start) == 1, start
stop = [i for i, l in enumerate(lines) if 'uint64_t _d0 = 0;' in l]
assert len(stop) == 1 and stop[0] > start[0]
end = stop[0] - 1
while lines[end].strip() != "}":
    end -= 1
assert lines[end].strip() == "}", repr(lines[end])
block = r'''	{ extern void piano_gicv3_init(void); extern volatile uint8_t *piano_gic_all_rd;
	  uint64_t _cfrq; volatile uint8_t *_g; uint32_t _b27 = 1u << 27;
	  piano_gicv3_init();
	  __asm__ volatile("msr daifset, #3");
	  __builtin_arm_wsr64("S3_0_C12_C12_7", 1);
	  __builtin_arm_wsr64("S3_0_C4_C6_0", 0xff);
	  __asm__ volatile("mrs %0, cntfrq_el0" : "=r"(_cfrq));
	  _g = piano_gic_all_rd;
	  if (_g == NULL) { printf("piano-reset: s114 sweep no map\\n"); }
	  else { for (uint32_t _f = 0; _f < 8; _f++) {
	      volatile uint8_t *_ff = _g + (uint64_t)_f * 0x40000ULL; uint32_t _tl = *(volatile uint32_t *)(_ff + 8);
	      if (_tl == 0xffffffffu) { printf("piano-reset: s114 sweep end %u\\n", _f); break; }
	      { uint32_t _wk = *(volatile uint32_t *)(_ff + 0x14); *(volatile uint32_t *)(_ff + 0x14) = _wk & ~2u; }
	      __builtin_arm_dmb(0xb);
	      *(volatile uint32_t *)(_ff + 0x10080) |= _b27;
	      *(volatile uint8_t *)(_ff + 0x10400 + 27) = 0xa0;
	      *(volatile uint32_t *)(_ff + 0x10100) |= _b27;
	      printf("piano-reset: s114 fr %u typer %x en %x\\n", _f, _tl, *(volatile uint32_t *)(_ff + 0x10100));
	    } }
	  __builtin_arm_wsr64("CNTV_TVAL_EL0", _cfrq / 64);
	  __builtin_arm_wsr64("CNTV_CTL_EL0", 1);
	  __builtin_arm_isb(ISB_SY);
	  for (int _i = 0; _i < 40; _i++) { uint64_t _w; uint32_t _mask = 0;
	    clock_interval_to_deadline(2, 1000000, &_w); while (mach_absolute_time() < _w) { }
	    if (_g != NULL) { uint32_t _f; for (_f = 0; _f < 8; _f++) { volatile uint8_t *_ff = _g + (uint64_t)_f * 0x40000ULL;
	      if (*(volatile uint32_t *)(_ff + 0x10200) & (1u << 27)) _mask |= 1u << _f; } }
	    printf("piano-reset: s114[%d] hp %llx ctl %llx pndmask %x\\n", _i, __builtin_arm_rsr64("S3_0_C12_C12_2"), __builtin_arm_rsr64("CNTV_CTL_EL0"), _mask); }
	}'''
lines[start[0]:end + 1] = block.split("\n")
src = "\n".join(lines)
src = src.replace("ufs113 sweep eight redistributor frames only", "ufs114 masked sampling of ppi27 pending")
pathlib.Path("/private/tmp/mkpaclr114.py").write_text(src)
print("wrote mkpaclr114.py", len(src))


