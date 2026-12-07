from pathlib import Path
src = Path('/private/tmp/mkpaclr124.py')
s = src.read_text()
s = s.replace('/private/tmp/piano-paclr124', '/private/tmp/piano-paclr125')
s = s.replace('piano-ufs124.kc', 'piano-ufs125.kc')
s = s.replace('s124', 's125')
a1 = "\tif (piano_idle_tick_on == 0 || piano_reset_after_ns == 0) {\n\t\treturn;\n\t}\n"
assert s.count(a1) == 1, s.count(a1)
b1 = r'''	{ static unsigned s125_c; if (s125_c < 3) { printf("piano-reset: s125 idle tick call %u on %u ns %llu\n", s125_c, (unsigned)piano_idle_tick_on, piano_reset_after_ns); s125_c++; } }
''' + a1
s = s.replace(a1, b1, 1)
a2 = r'_idle + _a + "\tpiano_idle_tick();\n"'
assert s.count(a2) == 1, s.count(a2)
b2 = r'_idle + _a + "\t{ static unsigned s125_i; if (s125_i < 3) { printf(\"piano-reset: s125 idle enter %u tick_on %u\\n\", s125_i, (unsigned)piano_idle_tick_on); s125_i++; } }\n\tpiano_idle_tick();\n"'
s = s.replace(a2, b2, 1)
a3 = r"\t  thread_block(THREAD_CONTINUE_NULL);\n"
assert s.count(a3) == 1, s.count(a3)
b3 = a3 + r'\t  printf(\"piano-reset: s125 ticker resumed\\n\");\n'
s = s.replace(a3, b3, 1)
Path('/private/tmp/mkpaclr125.py').write_text(s)
print("wrote125", len(s))