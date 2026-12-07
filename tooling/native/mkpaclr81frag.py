import pathlib
src = pathlib.Path('/private/tmp/paclr80-gic.frag').read_text()
d = src

# 1. Arm the virtual timer far enough out that enabling it cannot create a
# level storm before rtclock_init() programs the first real deadline.
old_tail = '''\tprintf("pg: hppir %llx igrpen0 %llx igrpen1 %llx sre %llx\\n",
\t    __builtin_arm_rsr64("S3_0_C12_C12_2"),
\t    __builtin_arm_rsr64("S3_0_C12_C12_6"),
\t    __builtin_arm_rsr64("S3_0_C12_C12_7"),
\t    __builtin_arm_rsr64("S3_0_C12_C12_5"));
}'''
new_tail = '''\tprintf("pg: hppir %llx igrpen0 %llx igrpen1 %llx sre %llx\\n",
\t    __builtin_arm_rsr64("S3_0_C12_C12_2"),
\t    __builtin_arm_rsr64("S3_0_C12_C12_6"),
\t    __builtin_arm_rsr64("S3_0_C12_C12_7"),
\t    __builtin_arm_rsr64("S3_0_C12_C12_5"));
\t/* fiq_context_init(TRUE) runs immediately after this and only sets
\t * ENABLE. CNTV_TVAL resets to an unknown value, usually 0, which makes
\t * CVAL already past and PPI 27 level-assert forever before the vector
\t * table and rtclock are ready. Park the first deadline ~112 s out;
\t * rtclock_init() -> setPop() overwrites TVAL with the real deadline.
\t */
\t__builtin_arm_wsr64("CNTV_TVAL_EL0", 0x7fffffffu);
\t__builtin_arm_isb(ISB_SY);
\tprintf("pg: armed tv %llx cval %llx ctl %llx\\n",
\t    __builtin_arm_rsr64("CNTV_TVAL_EL0"),
\t    __builtin_arm_rsr64("CNTV_CVAL_EL0"),
\t    __builtin_arm_rsr64("CNTV_CTL_EL0"));
}'''
assert d.count(old_tail) == 1, 'tail'
d = d.replace(old_tail, new_tail, 1)

# 2. Probe must be read-only; forcing TVAL leaves a past deadline behind.
old_probe = '''\tctl = __builtin_arm_rsr64("CNTV_CTL_EL0");
\t/* fiq_context_init() sets only ENABLE; nothing arms CVAL yet. Force a
\t * short deadline so PPI 27 must assert if the route exists at all.
\t */
\t__builtin_arm_wsr64("CNTV_TVAL_EL0", 40000);\t/* ~2 ms at 19.2 MHz */
\t__builtin_arm_isb(ISB_SY);
'''
new_probe = '''\tctl = __builtin_arm_rsr64("CNTV_CTL_EL0");
\t/* Read-only probe: piano_gicv3_init() parked the first deadline far
\t * enough out that nothing asserts while interrupts are still masked.
\t */
'''
assert d.count(old_probe) == 1, 'probe'
d = d.replace(old_probe, new_probe, 1)
d = d.replace('paclr73', 'paclr81')
pathlib.Path('/private/tmp/paclr81-gic.frag').write_text(d)
print('wrote paclr81-gic.frag', len(d))