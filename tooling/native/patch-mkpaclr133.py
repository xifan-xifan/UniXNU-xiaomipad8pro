import pathlib
t = pathlib.Path("/private/tmp/mkpaclr132.py").read_text()
t = t.replace("piano-paclr132", "piano-paclr133")
old = "thread_yield_to_preemption();"
assert t.count(old) == 1, t.count(old)
t = t.replace(old, "if ((_ticks % 100u) == 0u) { thread_yield_to_preemption(); }", 1)
open("/private/tmp/mkpaclr133.py", "w", newline="\n").write(t)
print("wrote mkpaclr133.py")