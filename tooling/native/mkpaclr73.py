import pathlib
s = pathlib.Path('/private/tmp/paclr72-build.py').read_text()
s = s.replace('/private/tmp/paclr72', '/private/tmp/paclr73')
s = s.replace('/private/tmp/piano-paclr72', '/private/tmp/piano-paclr73')
s = s.replace('paclr72: GICv3 setup with DS-aware FIQ/IRQ timer delivery',
              'paclr73: enable group 1 through GICD_CTLR bit 0 when DS is set')
start = s.index('_gic = r"""')
end = s.index('"""\nap = ap.replace("collection_base_pointers);"')
frag = pathlib.Path('/private/tmp/paclr73-gic.frag').read_text().replace('\r\n', '\n')
s = s[:start] + '_gic = r"""\n' + frag + '"""' + s[end + 3:]
s = s.replace('print("paclr72 gic patch", len(ap))', 'print("paclr73 gic patch", len(ap))')
pathlib.Path('/private/tmp/paclr73-build.py').write_text(s)
print('wrote paclr73-build.py', len(s))