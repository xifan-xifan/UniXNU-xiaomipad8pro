from pathlib import Path
src = Path('/private/tmp/mkpaclr122.py')
s = src.read_text()
s = s.replace('/private/tmp/piano-paclr122', '/private/tmp/piano-paclr123')
s = s.replace('piano-ufs122.kc', 'piano-ufs123.kc')
s = s.replace('s122', 's123')
insert = r'''_a = "\t  uint64_t _ticks = 0;\n\t  for (;;) {\n"
_b = "\t  uint64_t _ticks = 0;\n\t  (void)_ticks;\n\t  printf(\"piano-reset: s123 ticker yields to idle ticks\\n\");\n\t  piano_idle_tick_on = 1;\n\t  return;\n\t  for (;;) {\n"
assert _mr.count(_a) == 1, ("yield", _mr.count(_a))
_mr = _mr.replace(_a, _b, 1)

_idle = r"""
uint8_t piano_idle_tick_on;
static void piano_psci_reset(void);
void piano_watchdog_ping(void);

static void
piano_idle_tick(void)
{
	static uint64_t ticks;
	static uint64_t idle_cfrq;
	static int armed;
	uint64_t st, iar, now_ns;
	extern uint64_t piano_gic_irqs; extern void rtclock_intr(unsigned int);

	if (piano_idle_tick_on == 0 || piano_reset_after_ns == 0) {
		return;
	}
	if (idle_cfrq == 0) {
		__asm__ volatile("mrs %0, cntfrq_el0" : "=r"(idle_cfrq));
		__builtin_arm_wsr64("CNTV_TVAL_EL0", idle_cfrq / 64);
		__builtin_arm_wsr64("CNTV_CTL_EL0", 1);
		__builtin_arm_isb(ISB_SY);
		armed = 1;
		return;
	}
	st = __builtin_arm_rsr64("CNTV_CTL_EL0");
	if (((st & 4) == 0) && armed) {
		return;
	}
	armed = 0;
	iar = __builtin_arm_rsr64("S3_0_C12_C12_0");
	if ((iar & 0xffffffu) < 1020u) {
		__builtin_arm_wsr64("S3_0_C12_C12_1", iar);
		__builtin_arm_isb(ISB_SY);
	}
	__builtin_arm_wsr64("CNTV_CTL_EL0", 2);
	__builtin_arm_isb(ISB_SY);
	__asm__ volatile("msr daifset, #0xf" ::: "memory");
	if ((iar & 0xffffffu) == 27u) {
		piano_gic_irqs++;
		rtclock_intr(0);
	}
	__builtin_arm_wsr64("CNTV_TVAL_EL0", idle_cfrq / 1000);
	__builtin_arm_wsr64("CNTV_CTL_EL0", 1);
	__builtin_arm_isb(ISB_SY);
	armed = 1;
	ticks++;
	piano_watchdog_ping();
	if ((ticks % 1000u) == 0u) {
		absolutetime_to_nanoseconds(mach_absolute_time(), &now_ns);
		printf("piano-reset: s123 idle tick %llu iar %llx irq %llu now %llu\n", ticks, iar, piano_gic_irqs, now_ns);
	}
	absolutetime_to_nanoseconds(mach_absolute_time(), &now_ns);
	if (now_ns >= piano_reset_after_ns) {
		printf("piano-reset-after: %llu s reached, PSCI SYSTEM_RESET\n", piano_reset_after_ns / NSEC_PER_SEC);
		delay(200000);
		piano_psci_reset();
	}
}

"""
_a = "void\nmachine_idle(void)\n{\n"
assert _mr.count(_a) == 1, ("machine_idle", _mr.count(_a))
_mr = _mr.replace(_a, _idle + _a + "\tpiano_idle_tick();\n", 1)
'''
needle = '(dst / "machine_routines.c").write_text(_mr)\n'
assert s.count(needle) == 1
s = s.replace(needle, insert + needle, 1)
with open('/private/tmp/mkpaclr123.py', 'w', newline='') as f:
    f.write(s)
print('wrote mkpaclr123.py', len(s))