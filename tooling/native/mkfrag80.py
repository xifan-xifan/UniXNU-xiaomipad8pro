import pathlib
src = pathlib.Path(r"tooling/native/paclr79-gic.frag").read_text().replace("\r\n", "\n")
old = """	if (id == PIANO_TIMER_INTID) {
		piano_gic_irqs++;
		if (piano_gic_irqs < 4) {
			printf("pg: timer irq %llu\\n", piano_gic_irqs);
		}
		rtclock_intr(FALSE);"""
new = """	if (id == PIANO_TIMER_INTID) {
		piano_gic_irqs++;
		if (piano_gic_irqs < 8) {
			printf("pg: timer irq %llu ctl %llx\\n", piano_gic_irqs,
			    __builtin_arm_rsr64("CNTV_CTL_EL0"));
		}
		/* The deadline can be EndOfAllTime while CVAL stays in the past,
		 * so the level line would re-assert forever. Mask it; rtclock_intr
		 * unmasks again when it arms the next deadline.
		 */
		__builtin_arm_wsr64("CNTV_CTL_EL0", 2);
		__builtin_arm_isb(ISB_SY);
		rtclock_intr(FALSE);"""
assert old in src
src = src.replace(old, new, 1)
pathlib.Path(r"tooling/native/paclr80-gic.frag").write_text(src.replace("\n", "\r\n"), newline="")
print("ok")
