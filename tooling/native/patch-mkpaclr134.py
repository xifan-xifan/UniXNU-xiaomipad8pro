import pathlib
t = pathlib.Path("/private/tmp/mkpaclr133.py").read_text()
t = t.replace("piano-paclr133", "piano-paclr134")
old = "if ((_ticks % 100u) == 0u) { thread_yield_to_preemption(); }"
assert t.count(old) == 1
new = old + """
\t    __asm__ volatile("msr daifclr, #2" ::: "memory");
\t    { uint64_t _u = mach_absolute_time() + 19200; while (mach_absolute_time() < _u) { } }
\t    __asm__ volatile("msr daifset, #2" ::: "memory");"""
t = t.replace(old, new, 1)
open("/private/tmp/mkpaclr134.py", "w", newline="\n").write(t)
print("wrote mkpaclr134.py")