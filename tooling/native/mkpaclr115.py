import pathlib
src = pathlib.Path("/private/tmp/mkpaclr114.py").read_text()
src = src.replace("/private/tmp/piano-paclr114", "/private/tmp/piano-paclr115")
src = src.replace("piano-ufs114.kc", "piano-ufs115.kc")
assert src.count("static uint64_t piano_gic_irqs;") == 1
src = src.replace("static uint64_t piano_gic_irqs;", "uint64_t piano_gic_irqs;")
# unmask right after arming a 5 ms deadline so the handler can run
assert src.count('__asm__ volatile("msr daifset, #3");') == 1
src = src.replace('__asm__ volatile("msr daifset, #3");', '__asm__ volatile("msr daifset, #3"); /* stay masked through the sweep */')
old = '''	  __builtin_arm_wsr64("CNTV_TVAL_EL0", _cfrq / 64);
	  __builtin_arm_wsr64("CNTV_CTL_EL0", 1);
	  __builtin_arm_isb(ISB_SY);'''
new = '''	  __builtin_arm_wsr64("CNTV_TVAL_EL0", _cfrq / 64);
	  __builtin_arm_wsr64("CNTV_CTL_EL0", 1);
	  __builtin_arm_isb(ISB_SY);
	  __asm__ volatile("msr daifclr, #3");
	  { extern uint64_t piano_gic_irqs; printf("piano-reset: s115 irq0 %llu cval %llx cnt %llx\\n", piano_gic_irqs, __builtin_arm_rsr64("CNTV_CVAL_EL0"), __builtin_arm_rsr64("CNTVCT_EL0")); }'''
assert src.count(old) == 1
src = src.replace(old, new)
old2 = r'''	    printf("piano-reset: s114[%d] hp %llx ctl %llx pndmask %x\\n", _i, __builtin_arm_rsr64("S3_0_C12_C12_2"), __builtin_arm_rsr64("CNTV_CTL_EL0"), _mask); }'''
new2 = r'''	    { extern uint64_t piano_gic_irqs; printf("piano-reset: s115[%d] hp %llx ctl %llx pnd %x irq %llu cval %llx\\n", _i, __builtin_arm_rsr64("S3_0_C12_C12_2"), __builtin_arm_rsr64("CNTV_CTL_EL0"), _mask, piano_gic_irqs, __builtin_arm_rsr64("CNTV_CVAL_EL0")); } }'''
assert src.count(old2) == 1
src = src.replace(old2, new2)
src = src.replace("ufs114 masked sampling of ppi27 pending", "ufs115 deliver ppi27 after the masked sweep")
pathlib.Path("/private/tmp/mkpaclr115.py").write_text(src)
print("wrote mkpaclr115.py", len(src))

