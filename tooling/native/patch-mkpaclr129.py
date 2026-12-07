import pathlib
t = pathlib.Path("/private/tmp/mkpaclr128.py").read_text()
t = t.replace("piano-paclr128", "piano-paclr129")
start = t.index("\t{ uint64_t _cfrq;")
end = t.index("\t  extern uint64_t piano_gic_irqs; extern void rtclock_intr(unsigned int);", start)
repl = r'''	{ extern volatile uint8_t *piano_gic_all_rd;
	  uint64_t _cfrq; volatile uint8_t *_g; uint32_t _b27 = 1u << 27;
	  __asm__ volatile("msr daifset, #3");
	  __builtin_arm_wsr64("S3_0_C12_C12_5", 1);
	  __builtin_arm_wsr64("S3_0_C12_C12_7", 1);
	  __builtin_arm_wsr64("S3_0_C4_C6_0", 0xff);
	  __asm__ volatile("mrs %0, cntfrq_el0" : "=r"(_cfrq));
	  _g = piano_gic_all_rd;
	  if (_g == NULL) { printf("piano-reset: s129 no map\\n"); }
	  else { uint32_t _on = 0; for (uint32_t _f = 0; _f < 8; _f++) {
	      volatile uint8_t *_ff = _g + (uint64_t)_f * 0x40000ULL;
	      uint32_t _tl = *(volatile uint32_t *)(_ff + 8);
	      if (_tl == 0xffffffffu) { break; }
	      { uint32_t _wk = *(volatile uint32_t *)(_ff + 0x14); *(volatile uint32_t *)(_ff + 0x14) = _wk & ~2u; }
	      __builtin_arm_dmb(0xb);
	      *(volatile uint32_t *)(_ff + 0x10080) |= _b27;
	      *(volatile uint8_t *)(_ff + 0x10400 + 27) = 0xa0;
	      *(volatile uint32_t *)(_ff + 0x10100) |= _b27;
	      _on++;
	    } printf("piano-reset: s129 redistributors on %u\\n", _on); }
	  __builtin_arm_wsr64("CNTV_TVAL_EL0", _cfrq / 1000);
	  __builtin_arm_wsr64("CNTV_CTL_EL0", 1);
	  __builtin_arm_isb(ISB_SY);
	  __builtin_arm_wsr64("S3_0_C12_C12_7", 1);
	  printf("piano-reset: s129 ticker armed frq %llu\\n", _cfrq);
'''
t = t[:start] + repl + t[end:]
open("/private/tmp/mkpaclr129.py", "w", newline="\n").write(t)
print("wrote mkpaclr129.py")