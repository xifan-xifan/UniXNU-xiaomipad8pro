import pathlib
t = pathlib.Path("/private/tmp/mkpaclr126.py").read_text()
t = t.replace("piano-paclr126", "piano-paclr132")
old = "thread_block_reason(THREAD_CONTINUE_NULL, NULL, AST_YIELD);"
assert t.count(old) == 1, t.count(old)
t = t.replace(old, "thread_yield_to_preemption();", 1)
open("/private/tmp/mkpaclr132.py", "w", newline="\n").write(t)
print("wrote mkpaclr132.py")