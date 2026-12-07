import pathlib
s = pathlib.Path('/private/tmp/paclr71-build.py').read_text()
s = s.replace('/private/tmp/paclr71', '/private/tmp/paclr72')
s = s.replace('/private/tmp/piano-paclr71', '/private/tmp/piano-paclr72')
s = s.replace('paclr71: program GICv3 so the architected timer reaches sleh_fiq',
              'paclr72: GICv3 setup with DS-aware FIQ/IRQ timer delivery')
start = s.index('_gic = r"""')
end = s.index('"""\nap = ap.replace("collection_base_pointers);"')
frag = pathlib.Path('/private/tmp/paclr72-gic.frag').read_text().replace('\r\n', '\n')
s = s[:start] + '_gic = r"""\n' + frag + '"""' + s[end + 3:]
s = s.replace('print("paclr71 gic patch", len(ap))', 'print("paclr72 gic patch", len(ap))')
pathlib.Path('/private/tmp/paclr72-build.py').write_text(s)
print('wrote paclr72-build.py', len(s))
print('trees', s.count('/private/tmp/piano-paclr72'), 'frag_marker', 'piano-gic-irq' in s)