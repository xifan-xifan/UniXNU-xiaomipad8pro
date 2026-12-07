import pathlib
s = pathlib.Path('/private/tmp/paclr72-build.py').read_text()
s = s.replace('/private/tmp/paclr72', '/private/tmp/paclr79')
s = s.replace('/private/tmp/piano-paclr72', '/private/tmp/piano-paclr79')
s = s.replace('paclr72: GICv3 setup with DS-aware FIQ/IRQ timer delivery',
              'paclr79: probe PPI27 pending state after the virtual timer is enabled')
start = s.index('_gic = r"""')
end = s.index('"""\nap = ap.replace("collection_base_pointers);"')
frag = pathlib.Path('/private/tmp/paclr79-gic.frag').read_text().replace('\r\n', '\n')
s = s[:start] + '_gic = r"""\n' + frag + '"""' + s[end + 3:]
s = s.replace('ap = ap.replace(_b, "\\tpiano_gicv3_init();\\n" + _b)',
              'ap = ap.replace(_b, "\\tpiano_gicv3_init();\\n" + _b + "\\tpiano_gicv3_probe();\\n")')
s = s.replace('print("paclr72 gic patch", len(ap))', 'print("paclr79 gic patch", len(ap))')
pathlib.Path('/private/tmp/paclr79-build.py').write_text(s)
print('wrote paclr79-build.py', len(s), 'probe-splice' if 'piano_gicv3_probe();\\n' in s else 'NO-PROBE')


