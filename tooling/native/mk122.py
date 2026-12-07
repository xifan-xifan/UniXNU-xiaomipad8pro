from pathlib import Path
src = Path('/private/tmp/mkpaclr121.py')
with src.open('r', newline='') as f:
    s = f.read()
s = s.replace('/private/tmp/piano-paclr121', '/private/tmp/piano-paclr122')
s = s.replace('piano-ufs121.kc', 'piano-ufs122.kc')
s = s.replace('s121', 's122')
insert = r'''
_a = "\\t  for (;;) {\\n\\t    uint64_t _st, _w, _iar;\\n"
_b = "\\t  for (;;) {\\n\\t    uint64_t _st, _w, _iar;\\n\\t    __asm__ volatile(\\"msr daifset, #0xf\\" ::: \\"memory\\");\\n"
assert _mr.count(_a) == 1, ("daif set", _mr.count(_a))
_mr = _mr.replace(_a, _b, 1)
_a = "if ((_iar & 0xffffffu) == 27u) { piano_gic_irqs++; rtclock_intr(0); }"
_b = "if ((_iar & 0xffffffu) == 27u) { piano_gic_irqs++; __asm__ volatile(\\"msr daifset, #0xf\\" ::: \\"memory\\"); rtclock_intr(0); if (_ticks < 3) { printf(\\"piano-reset: s122 rt returned\\\\n\\"); } }"
assert _mr.count(_a) == 1, ("rt call", _mr.count(_a))
_mr = _mr.replace(_a, _b, 1)
'''
needle = '(dst / "machine_routines.c").write_text(_mr)\n'
assert s.count(needle) == 1, s.count(needle)
s = s.replace(needle, insert + needle, 1)
with open('/private/tmp/mkpaclr122.py', 'w', newline='') as f:
    f.write(s)
print('wrote mkpaclr122.py', len(s))