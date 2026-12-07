import pathlib, re
src = pathlib.Path("/private/tmp/mkpaclr126.py")
t = src.read_text()
t = t.replace('piano-paclr126', 'piano-paclr127')
assert 'piano-paclr127' in t

anchor = 'shutil.copy2(root / "src/osfmk/kern/clock.c", dst / "clock.c")'
assert t.count(anchor) == 1
t = t.replace(anchor, anchor + '\ncp = "extern void piano_delay_timer_service(void);\\n" + (dst / "clock.c").read_text()\n(dst / "clock.c").write_text(cp)\n', 1)
pat = re.compile(r'while \(mach_absolute_time\(\) < piano_deadline\) \{\s*\}')
t, n = pat.subn('while (mach_absolute_time() < piano_deadline) { piano_delay_timer_service(); }', t)
assert n == 2, n

helper = r'''volatile uint64_t piano_delay_ticks;
void
piano_delay_timer_service(void)
{
	static uint64_t next;
	static volatile uint32_t in_service;
	uint64_t frq, now, ctl, daif;
	extern void rtclock_intr(unsigned int);
	if (in_service) { return; }
	now = mach_absolute_time();
	if (now < next) { return; }
	in_service = 1;
	__asm__ volatile("mrs %0, cntfrq_el0" : "=r"(frq));
	ctl = __builtin_arm_rsr64("CNTV_CTL_EL0");
	if ((ctl & 1u) == 0u) {
		__builtin_arm_wsr64("CNTV_TVAL_EL0", frq / 1000);
		__builtin_arm_wsr64("CNTV_CTL_EL0", 1);
		__builtin_arm_isb(ISB_SY);
		ctl = __builtin_arm_rsr64("CNTV_CTL_EL0");
	}
	if (ctl & 4u) {
		uint64_t iar;
		__asm__ volatile("mrs %0, daif" : "=r"(daif));
		__asm__ volatile("msr daifset, #0xf" ::: "memory");
		iar = __builtin_arm_rsr64("S3_0_C12_C12_0");
		if ((iar & 0xffffffu) < 1020u) {
			__builtin_arm_wsr64("S3_0_C12_C12_1", iar);
			__builtin_arm_isb(ISB_SY);
		}
		__builtin_arm_wsr64("CNTV_CTL_EL0", 2);
		__builtin_arm_isb(ISB_SY);
		if ((iar & 0xffffffu) == 27u) {
			extern uint64_t piano_gic_irqs;
			piano_gic_irqs++;
			rtclock_intr(0);
		}
		__asm__ volatile("msr daif, %0" :: "r"(daif) : "memory");
		next = mach_absolute_time() + frq / 1000;
		piano_delay_ticks++;
		if (piano_delay_ticks <= 3u || (piano_delay_ticks & 1023u) == 0u) {
			printf("piano-reset: delay-service %llu thread=%p daif=%llx\\n", piano_delay_ticks, (void *)current_thread(), daif);
		}
	}
	in_service = 0;
}

'''
needle = 'static void\npiano_reset_spin(void *param __unused, wait_result_t wr __unused)'
assert t.count(needle) == 1, t.count(needle)
t = t.replace(needle, helper + needle, 1)

old = 'thread_block_reason(THREAD_CONTINUE_NULL, NULL, AST_YIELD);'
assert t.count(old) == 1, t.count(old)
t = t.replace(old, 'thread_yield_to_preemption();', 1)

open("/private/tmp/mkpaclr127.py", "w", newline="\n").write(t)
print("wrote mkpaclr127.py", len(t))