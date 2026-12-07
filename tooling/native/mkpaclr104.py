import pathlib
src = pathlib.Path("/private/tmp/mkpaclr103.py").read_text()
src = src.replace("/private/tmp/piano-paclr103", "/private/tmp/piano-paclr104")
old = r'\u0009\u0009\u0009__asm__ volatile("yield");'
assert src.count(old) == 1, src.count(old)
src = src.replace(old, r'\u0009\u0009\u0009thread_block(THREAD_CONTINUE_NULL);', 1)
assert "piano-reset: spin %llu" in src
src = src.replace('ufs103 spin reset ticker installed', 'ufs104 yielding reset ticker installed')
pathlib.Path("/private/tmp/mkpaclr104.py").write_text(src)
print("wrote mkpaclr104.py")
