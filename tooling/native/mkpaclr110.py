import pathlib
src = pathlib.Path("/private/tmp/mkpaclr109.py").read_text()
src = src.replace("/private/tmp/piano-paclr109", "/private/tmp/piano-paclr110")
src = src.replace("piano-ufs109.kc", "piano-ufs110.kc")
lines = src.split("\n")
idx = [i for i, l in enumerate(lines) if "spin ticker run thread=%p" in l]
assert len(idx) == 1, idx
ins = [
 "\t{ uint64_t _cfrq; __asm__ volatile(\"mrs %0, cntfrq_el0\" : \"=r\"(_cfrq));",
 "\t  cpu_data_t *_cd = getCpuDatap();",
 "\t  printf(\"piano-reset: cntfrq %llu hppir1 %llx vbar %llx ih %p ctl %llx cval %llx\\\\n\", _cfrq, __builtin_arm_rsr64(\"S3_0_C12_C12_2\"), __builtin_arm_rsr64(\"vbar_el1\"), _cd->interrupt_handler, __builtin_arm_rsr64(\"CNTV_CTL_EL0\"), __builtin_arm_rsr64(\"CNTV_CVAL_EL0\"));",
 "\t  __builtin_arm_wsr64(\"CNTV_TVAL_EL0\", _cfrq / 8);",
 "\t  __builtin_arm_wsr64(\"CNTV_CTL_EL0\", 1);",
 "\t  __builtin_arm_isb(ISB_SY);",
 "\t  for (int _i = 0; _i < 10; _i++) { uint64_t _w; clock_interval_to_deadline(10, 1000000, &_w); while (mach_absolute_time() < _w) { } printf(\"piano-reset: hppir1[%d] %llx ctl %llx\\\\n\", _i, __builtin_arm_rsr64(\"S3_0_C12_C12_2\"), __builtin_arm_rsr64(\"CNTV_CTL_EL0\")); }",
 "\t}",
]
lines[idx[0]+1:idx[0]+1] = ins
src = "\n".join(lines)
src = src.replace("ufs109 spin ticker and media walk", "ufs110 arm arch timer in ticker")
pathlib.Path("/private/tmp/mkpaclr110.py").write_text(src)
print("wrote mkpaclr110.py", len(src))