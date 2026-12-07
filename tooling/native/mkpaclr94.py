import pathlib
s = pathlib.Path('/private/tmp/paclr93-build.py').read_text()
s = s.replace('/private/tmp/piano-paclr93', '/private/tmp/piano-paclr94')
s = s.replace('/private/tmp/paclr93', '/private/tmp/paclr94')
s = s.replace("'paclr93 gic patch'", "'paclr94 gic patch'")
step = r'''
_s6 = (dst / "startup.c").read_text()
_old6 = "\tbsd_init();\n"
assert _s6.count(_old6) == 1, _s6.count(_old6)
_pre = ("\textern int ml_early_cpu_max_number(void);\n"
        "\textern void ml_set_max_cpus(unsigned int);\n"
        "\textern void piano_pstore_hex(const char *, unsigned long long);\n"
        "\tunsigned int _emax = (unsigned int)ml_early_cpu_max_number();\n"
        "\tunsigned int _mmax = (unsigned int)machine_info.max_cpus;\n"
        "\tunsigned int _mset = _mmax ? _mmax : (_emax + 1);\n"
        "\tpiano_pstore_hex(\"EMAX\", (unsigned long long)_emax);\n"
        "\tpiano_pstore_hex(\"MMAX\", (unsigned long long)_mmax);\n"
        "\tml_set_max_cpus(_mset);\n"
        "\tpiano_pstore_hex(\"MSET\", (unsigned long long)_mset);\n")
_s6 = _s6.replace(_old6, _pre + _old6, 1)
(dst / "startup.c").write_text(_s6)
print("ufs94 publish max_cpus installed")
'''
anchor4 = 'print("ufs93 kperf skip installed")\n'
assert s.count(anchor4) == 1, s.count(anchor4)
s = s.replace(anchor4, anchor4 + step, 1)
pathlib.Path('/private/tmp/paclr94-build.py').write_text(s)
print('wrote paclr94-build.py', len(s))
