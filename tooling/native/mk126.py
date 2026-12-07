from pathlib import Path
src = Path('/private/tmp/mkpaclr122.py')
s = src.read_text()
s = s.replace('/private/tmp/piano-paclr122', '/private/tmp/piano-paclr126')
s = s.replace('piano-ufs122.kc', 'piano-ufs126.kc')
s = s.replace('s122', 's126')
a = "\t    _ticks++;\n"
assert s.count(a) == 1, s.count(a)
b = a + "\t    thread_block_reason(THREAD_CONTINUE_NULL, NULL, AST_YIELD);" + "\n"
s = s.replace(a, b, 1)
Path('/private/tmp/mkpaclr126.py').write_text(s)
print("wrote126b")