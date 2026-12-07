import pathlib
t = pathlib.Path("/private/tmp/mkpaclr127.py").read_text()
t = t.replace("piano-paclr127", "piano-paclr128")
start = t.index("\t{ extern void piano_gicv3_init(void);")
end = t.index("\t  extern uint64_t piano_gic_irqs; extern void rtclock_intr(unsigned int);", start)
repl = r'''	{ uint64_t _cfrq;
	  __asm__ volatile("mrs %0, cntfrq_el0" : "=r"(_cfrq));
	  __builtin_arm_wsr64("CNTV_TVAL_EL0", _cfrq / 64);
	  __builtin_arm_wsr64("CNTV_CTL_EL0", 1);
	  __builtin_arm_isb(ISB_SY);
	  __builtin_arm_wsr64("S3_0_C12_C12_7", 1);
	  printf("piano-reset: s128 ticker armed frq %llu\\n", _cfrq);
'''
t = t[:start] + repl + t[end:]
assert "s114 sweep" not in t
open("/private/tmp/mkpaclr128.py", "w", newline="\n").write(t)
print("wrote mkpaclr128.py")