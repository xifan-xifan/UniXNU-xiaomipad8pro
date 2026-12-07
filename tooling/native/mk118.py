import re
from pathlib import Path
srcp = Path('/private/tmp/mkpaclr117.py')
with srcp.open('r', newline='') as f:
    s = f.read()
s = s.replace('/private/tmp/piano-paclr117', '/private/tmp/piano-paclr118')
s = s.replace('piano-ufs117.kc', 'piano-ufs118.kc')
s = s.replace('s117', 's118')
block = '''\t  __builtin_arm_wsr64("CNTV_TVAL_EL0", _cfrq / 64);\n\t  __builtin_arm_wsr64("CNTV_CTL_EL0", 1);\n\t  __builtin_arm_isb(ISB_SY);\n\t  __builtin_arm_wsr64("S3_0_C12_C12_7", 1);\n\t  extern uint64_t piano_gic_irqs; extern void rtclock_intr(unsigned int);\n\t  uint64_t _ticks = 0;\n\t  for (;;) {\n\t    uint64_t _st, _w, _iar;\n\t    __builtin_arm_wsr64("CNTV_TVAL_EL0", _cfrq / 1000);\n\t    __builtin_arm_wsr64("CNTV_CTL_EL0", 1);\n\t    __builtin_arm_isb(ISB_SY);\n\t    clock_interval_to_deadline(5, 1000000, &_w);\n\t    do { _st = __builtin_arm_rsr64("CNTV_CTL_EL0"); } while (((_st & 4) == 0) && (mach_absolute_time() < _w));\n\t    _iar = __builtin_arm_rsr64("S3_0_C12_C12_0");\n\t    if ((_iar & 0xffffffu) < 1020u) { __builtin_arm_wsr64("S3_0_C12_C12_1", _iar); __builtin_arm_isb(ISB_SY); }\n\t    __builtin_arm_wsr64("CNTV_CTL_EL0", 2);\n\t    __builtin_arm_isb(ISB_SY);\n\t    if (_ticks < 3) { printf("piano-reset: s118 pre-rtclock tick %llu st %llx iar %llx irq %llu\\\\n", _ticks, _st, _iar, piano_gic_irqs); }\n\t    if ((_iar & 0xffffffu) == 27u) { piano_gic_irqs++; rtclock_intr(0); }\n\t    _ticks++;\n\t    piano_watchdog_ping();\n\t    if ((_ticks <= 8) || ((_ticks % 1000u) == 0u)) { uint64_t _now; absolutetime_to_nanoseconds(mach_absolute_time(), &_now); printf("piano-reset: s118 tick %llu iar %llx irq %llu now %llu\\\\n", _ticks, _iar, piano_gic_irqs, _now); }\n\t    uint64_t _now2; absolutetime_to_nanoseconds(mach_absolute_time(), &_now2);\n\t    if (_now2 >= piano_reset_after_ns) { printf("piano-reset-after: %llu s reached, PSCI SYSTEM_RESET\\\\n", piano_reset_after_ns / NSEC_PER_SEC); delay(200000); piano_psci_reset(); }\n\t  }\n\t}\n'''
pat = re.compile(r'(?s)\t  __builtin_arm_wsr64\("CNTV_TVAL_EL0", _cfrq / 64\);.*?(?=\r?\n\\u0009for \(;;\) \{)')
s, n = pat.subn(lambda m: block, s)
assert n == 1, n
with open('/private/tmp/mkpaclr118.py', 'w', newline='') as f:
    f.write(s)
print('wrote mkpaclr118.py', len(s))
