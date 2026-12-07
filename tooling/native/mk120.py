from pathlib import Path
src = Path('/private/tmp/mkpaclr119.py')
with src.open('r', newline='') as f:
    s = f.read()
s = s.replace('/private/tmp/piano-paclr119', '/private/tmp/piano-paclr120')
s = s.replace('piano-ufs119.kc', 'piano-ufs120.kc')
s = s.replace('s119', 's120')
insert = '_t = _t.replace(chr(9) + "unixnu_dwc3_poll();", chr(9) + "/* s120 skip dwc3 poll in ticker */", 1)\n'
needle = '_t = _rt.read_text()\n'
assert s.count(needle) == 1, s.count(needle)
s = s.replace(needle, needle + insert, 1)
with open('/private/tmp/mkpaclr120.py', 'w', newline='') as f:
    f.write(s)
print('wrote mkpaclr120.py', len(s))
