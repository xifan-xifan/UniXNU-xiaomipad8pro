from pathlib import Path
src = Path('/private/tmp/mkpaclr120.py')
with src.open('r', newline='') as f:
    s = f.read()
s = s.replace('/private/tmp/piano-paclr120', '/private/tmp/piano-paclr121')
s = s.replace('piano-ufs120.kc', 'piano-ufs121.kc')
s = s.replace('s120', 's121')
insert = r'''
_t = (dst / "rtclock.c").read_text()
_pairs = [
 ("\tcdp = getCpuDatap();\n", "\tif (s121_n < 2) printf(\"piano-reset: s121 cdp %llx\\n\", (unsigned long long)cdp);\n"),
 ("\tcdp->cpu_stat.timer_cnt++;\n", "\tif (s121_n < 2) printf(\"piano-reset: s121 stat ok\\n\");\n"),
 ("\tSCHED_STATS_INC(timer_pop_count);\n", "\tif (s121_n < 2) printf(\"piano-reset: s121 sched stat ok\\n\");\n"),
 ("\tassert(!ml_get_interrupts_enabled());\n", "\tif (s121_n < 2) printf(\"piano-reset: s121 assert ok\\n\");\n"),
 ("\tabstime = mach_absolute_time();\n", "\tif (s121_n < 2) printf(\"piano-reset: s121 abstime %llx idlepop %llx rtcpop %llx\\n\", (unsigned long long)abstime, (unsigned long long)cdp->cpu_idle_pop, (unsigned long long)cdp->rtcPop);\n"),
]
for _a, _b in _pairs:
    assert _t.count(_a) == 1, (_a, _t.count(_a))
    _t = _t.replace(_a, _a + _b, 1)
(dst / "rtclock.c").write_text(_t)
'''
needle = '_rt.write_text(_t)\n'
assert s.count(needle) == 1, s.count(needle)
s = s.replace(needle, needle + insert, 1)
with open('/private/tmp/mkpaclr121.py', 'w', newline='') as f:
    f.write(s)
print('wrote mkpaclr121.py', len(s))