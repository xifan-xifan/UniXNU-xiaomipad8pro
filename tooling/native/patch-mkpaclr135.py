import pathlib
t = pathlib.Path("/private/tmp/mkpaclr126.py").read_text()
t = t.replace("piano-paclr126", "piano-paclr135")
old = "\t    thread_block_reason(THREAD_CONTINUE_NULL, NULL, AST_YIELD);\n"
assert t.count(old) == 1, t.count(old)
t = t.replace(old, "", 1)
open("/private/tmp/mkpaclr135.py", "w", newline="\n").write(t)
print("wrote mkpaclr135.py")