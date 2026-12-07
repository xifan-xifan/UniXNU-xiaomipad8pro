import pathlib
p = pathlib.Path('/private/tmp/mkpaclr256.py')
lines = p.read_text().splitlines(keepends=True)
out = [ln for ln in lines if 'CNTV_CTL_EL0\\", 2)' not in ln]
assert len(lines) - len(out) == 1, len(lines) - len(out)
s = ''.join(out).replace('/private/tmp/piano-paclr256', '/private/tmp/piano-paclr264')
old2 = '''\\t\\t\\tcpu_data_t *_cdp = getCpuDatap();\\n"
'''
assert s.count(old2) == 1, ('cdp', s.count(old2))
s = s.replace(old2, '''\\t\\t\\tcpu_data_t *_cdp = getCpuDatap();\\n"
 "\\t\\t\\tstatic unsigned long _piano_ticks;\\n"
 "\\t\\t\\textern void piano_dbg_kv(unsigned int, unsigned long long);\\n"
''', 1)
old3 = '''\\t\\t\\t_cdp->cpu_decrementer = -1;\\n"
'''
assert s.count(old3) == 1, ('dec', s.count(old3))
s = s.replace(old3, old3 + ''' "\\t\\t\\t_piano_ticks++;\\n"
 "\\t\\t\\tpiano_dbg_kv(0x50, (unsigned long long)_piano_ticks);\\n"
''', 1)
k = s.find('_irq = ("')
assert 'CNTV_CTL_EL0' not in s[k:k+1500]
pathlib.Path('/private/tmp/mkpaclr264.py').write_text(s)
print('ok', len(s))
