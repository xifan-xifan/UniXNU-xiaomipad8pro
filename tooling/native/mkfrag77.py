import pathlib
src = pathlib.Path(r"tooling/native/paclr75-gic.frag").read_text().replace("\r\n", "\n")
old = """	ctl = __builtin_arm_rsr64("CNTV_CTL_EL0");
	w0 = *(volatile uint32_t *)(rd + PIANO_GICR_WAKER);"""
new = """	ctl = __builtin_arm_rsr64("CNTV_CTL_EL0");
	/* fiq_context_init() sets only ENABLE; nothing arms CVAL yet. Force a
	 * short deadline so PPI 27 must assert if the route exists at all.
	 */
	__builtin_arm_wsr64("CNTV_TVAL_EL0", 40000);	/* ~2 ms at 19.2 MHz */
	__builtin_arm_isb(ISB_SY);
	w0 = *(volatile uint32_t *)(rd + PIANO_GICR_WAKER);"""
assert old in src
src = src.replace(old, new, 1)
old2 = """	printf("pgp: ctl %llx w %x->%x pnd %x->%x hp %llx sre %llx irq %llu\\n",
	    ctl, w0, w1, p0, p1, hppir, sre, piano_gic_irqs);"""
new2 = old2 + """
	printf("pgp: ctl2 %llx cval %llx irq %llu\\n",
	    __builtin_arm_rsr64("CNTV_CTL_EL0"),
	    __builtin_arm_rsr64("CNTV_CVAL_EL0"), piano_gic_irqs);"""
assert old2 in src
src = src.replace(old2, new2, 1)
pathlib.Path(r"tooling/native/paclr77-gic.frag").write_text(src.replace("\n", "\r\n"), newline="")
print("ok", len(src))
