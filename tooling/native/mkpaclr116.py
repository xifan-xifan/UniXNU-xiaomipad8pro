import pathlib
src = pathlib.Path("/private/tmp/mkpaclr115.py").read_text()
src = src.replace("/private/tmp/piano-paclr115", "/private/tmp/piano-paclr116")
src = src.replace("piano-ufs115.kc", "piano-ufs116.kc")
lines = src.split("\n")
start = [i for i, l in enumerate(lines) if 'printf("piano-reset: s115 irq0' in l]
assert len(start) == 1, start
stop = [i for i, l in enumerate(lines) if 'uint64_t _d0 = 0;' in l]
assert len(stop) == 1
end = stop[0] - 1
while lines[end].strip() != "}":
    end -= 1
block = r'''	  { extern uint64_t piano_gic_irqs; extern void rtclock_intr(unsigned int); printf("piano-reset: s116 irq0 %llu cval %llx cnt %llx\\n", piano_gic_irqs, __builtin_arm_rsr64("CNTV_CVAL_EL0"), __builtin_arm_rsr64("CNTVCT_EL0")); }
	  __builtin_arm_wsr64("S3_0_C12_C12_7", 1);
	  for (int _i = 0; _i < 4; _i++) {
	    uint64_t _st; uint64_t _w; uint64_t _iar;
	    __builtin_arm_wsr64("CNTV_TVAL_EL0", _cfrq / 64);
	    __builtin_arm_wsr64("CNTV_CTL_EL0", 1);
	    __builtin_arm_isb(ISB_SY);
	    clock_interval_to_deadline(20, 1000000, &_w);
	    do { _st = __builtin_arm_rsr64("CNTV_CTL_EL0"); } while ((_st & 4) == 0 && mach_absolute_time() < _w);
	    printf("piano-reset: s116[%d] st %llx hp %llx\\n", _i, _st, __builtin_arm_rsr64("S3_0_C12_C12_2"));
	    _iar = __builtin_arm_rsr64("S3_0_C12_C12_0");
	    printf("piano-reset: s116[%d] iar %llx\\n", _i, _iar);
	    if ((_iar & 0xffffffu) < 1020u) { __builtin_arm_wsr64("S3_0_C12_C12_1", _iar); __builtin_arm_isb(ISB_SY); }
	    __builtin_arm_wsr64("CNTV_CTL_EL0", 2);
	    __builtin_arm_isb(ISB_SY);
	  }
	  printf("piano-reset: s116 pre-rtclock irq %llu\\n", piano_gic_irqs);
	  rtclock_intr(0);
	  printf("piano-reset: s116 post-rtclock ctl %llx cval %llx cnt %llx\\n", __builtin_arm_rsr64("CNTV_CTL_EL0"), __builtin_arm_rsr64("CNTV_CVAL_EL0"), __builtin_arm_rsr64("CNTVCT_EL0"));
	}'''
lines[start[0]:end + 1] = block.split("\n")
src = "\n".join(lines)
src = src.replace("ufs115 deliver ppi27 after the masked sweep", "ufs116 poll and acknowledge ppi27 by hand")
pathlib.Path("/private/tmp/mkpaclr116.py").write_text(src)
print("wrote mkpaclr116.py", len(src))
