import pathlib
src = pathlib.Path("/private/tmp/mkpaclr142.py").read_text()
out = src.replace("piano-paclr142", "piano-paclr143")
assert out.count("piano-paclr143") == 1
out = out.replace("piano-corecrypto-instr48", "piano-corecrypto-instr143")
assert out.count("piano-corecrypto-instr143") == 1

old = r"\u0009kern_return_t kr = kernel_thread_start(piano_simple_tick, NULL, &th);"
assert out.count(old) == 1, out.count(old)
out = out.replace(old, r'\u0009kern_return_t kr = KERN_FAILURE; th = NULL; printf("piano-reset: ticker off ufs143\\n");', 1)

mark = '(dst / "clock.c").write_text((dst / "clock.c").read_text() + _svc)'
assert out.count(mark) == 1
probe = r"""_probe = r'''
/* ufs143: is a real IRQ deliverable on the boot CPU? Once the delay service has
 * run for a few seconds, unmask DAIF for ~2 ms with the GIC handler installed
 * and see whether piano_gic_irqs moves. This tests the sleh_irq path from a
 * plain thread context, with no fabricated exception frame.
 */
volatile uint64_t piano_irq_probe_state;
void
piano_irq_unlock_probe(void)
{
    static int done;
    extern volatile uint8_t *piano_gic_all_rd;
    extern uint64_t piano_gic_irqs;
    uint64_t before, v0, v1, hp0, hp1;
    if (done || piano_gic_all_rd == NULL || piano_delay_ticks < 3000u) { return; }
    done = 1;
    before = piano_gic_irqs;
    hp0 = __builtin_arm_rsr64("S3_0_C12_C12_2");
    __builtin_arm_wsr64("CNTV_TVAL_EL0", 2000);
    __builtin_arm_wsr64("CNTV_CTL_EL0", 1);
    __builtin_arm_isb(ISB_SY);
    printf("piu: probe enter irq %llu hp %llx daif %llx ctl %llx\n", before, hp0,
        (unsigned long long)__builtin_arm_rsr64("DAIF"),
        __builtin_arm_rsr64("CNTV_CTL_EL0"));
    piano_irq_probe_state = 1;
    __asm__ volatile("msr daifclr, #3" ::: "memory");
    v0 = __builtin_arm_rsr64("CNTVCT_EL0");
    do { v1 = __builtin_arm_rsr64("CNTVCT_EL0"); } while ((v1 - v0) < 40000ull);
    __asm__ volatile("msr daifset, #3" ::: "memory");
    piano_irq_probe_state = 2;
    hp1 = __builtin_arm_rsr64("S3_0_C12_C12_2");
    printf("piu: probe exit irq %llu (+%llu) hp %llx tval %llx ctl %llx\n",
        piano_gic_irqs, piano_gic_irqs - before, hp1,
        __builtin_arm_rsr64("CNTV_TVAL_EL0"), __builtin_arm_rsr64("CNTV_CTL_EL0"));
}
'''
(dst / "clock.c").write_text((dst / "clock.c").read_text() + _svc + _probe)"""
out = out.replace(mark, probe, 1)

a = "if (in_service) { return; }"
assert out.count(a) == 1, out.count(a)
out = out.replace(a, a + chr(10) + chr(9) + "piano_irq_unlock_probe();", 1)
pathlib.Path("/private/tmp/mkpaclr143.py").write_text(out)
print("wrote mkpaclr143.py")
p = pathlib.Path("/private/tmp/mkpaclr143.py")
out = p.read_text()
a2 = "_svc = r'''"
assert out.count(a2) == 1, out.count(a2)
out = out.replace(a2, a2 + chr(10) + "void piano_irq_unlock_probe(void);" + chr(10), 1)
p.write_text(out)
print("declared probe")