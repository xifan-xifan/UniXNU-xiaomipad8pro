import pathlib
s = pathlib.Path('/private/tmp/paclr92-build.py').read_text()
s = s.replace('/private/tmp/piano-paclr92', '/private/tmp/piano-paclr93')
s = s.replace('/private/tmp/paclr92', '/private/tmp/paclr93')
s = s.replace("'paclr92 gic patch'", "'paclr93 gic patch'")
step = r'''
_s5 = (dst / "startup.c").read_text()
_old5 = "\tkperf_init_early();\n"
assert _s5.count(_old5) == 1, _s5.count(_old5)
_s5 = _s5.replace(_old5, "\textern void piano_pstore_hex(const char *, unsigned long long);\n\tpiano_pstore_hex(\"MAXCPU\", (unsigned long long)machine_info.max_cpus);\n\t/* ufs93: kperf skipped; ml_wait_max_cpus has no publisher yet */\n", 1)
(dst / "startup.c").write_text(_s5)
print("ufs93 kperf skip installed")
'''
anchor3 = 'print("ufs92 post-lockdown probes installed")\n'
assert s.count(anchor3) == 1, s.count(anchor3)
s = s.replace(anchor3, anchor3 + step, 1)
pathlib.Path('/private/tmp/paclr93-build.py').write_text(s)
print('wrote paclr93-build.py', len(s))
