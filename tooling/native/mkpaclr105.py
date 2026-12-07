import pathlib
src = pathlib.Path("/private/tmp/mkpaclr104.py").read_text()
src = src.replace("/private/tmp/piano-paclr104", "/private/tmp/piano-paclr105")
old = ("\\u0009\\u0009while (mach_absolute_time() < deadline) {\n"
       "\\u0009\\u0009\\u0009thread_block(THREAD_CONTINUE_NULL);\n"
       "\\u0009\\u0009}")
assert src.count(old) == 1, src.count(old)
new = ("\\u0009\\u0009uint64_t slice;\n"
       "\\u0009\\u0009clock_interval_to_deadline(1, NSEC_PER_SEC, &slice);\n"
       "\\u0009\\u0009while (mach_absolute_time() < deadline) {\n"
       "\\u0009\\u0009\\u0009if (mach_absolute_time() >= slice) {\n"
       "\\u0009\\u0009\\u0009\\u0009thread_block_reason(THREAD_CONTINUE_NULL, NULL, AST_YIELD);\n"
       "\\u0009\\u0009\\u0009\\u0009clock_interval_to_deadline(1, NSEC_PER_SEC, &slice);\n"
       "\\u0009\\u0009\\u0009}\n"
       "\\u0009\\u0009}")
src = src.replace(old, new, 1)
src = src.replace('ufs104 yielding reset ticker installed', 'ufs105 ast-yield reset ticker installed')
pathlib.Path("/private/tmp/mkpaclr105.py").write_text(src)
print("wrote mkpaclr105.py")
