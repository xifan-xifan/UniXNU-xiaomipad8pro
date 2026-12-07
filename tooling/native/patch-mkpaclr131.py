import pathlib
p = pathlib.Path("/private/tmp/mkpaclr130.py")
lines = p.read_text().splitlines(True)
out = []
done = 0
for line in lines:
    out.append(line)
    if "spin ticker run" in line:
        out.append("\tpiano_delay_ready = 1;\n")
        done += 1
assert done == 1, done
t = "".join(out).replace("piano-paclr130", "piano-paclr131")
t = t.replace("volatile uint64_t piano_delay_ticks;", "volatile int piano_delay_ready;\nvolatile uint64_t piano_delay_ticks;", 1)
old = "\tif (in_service) { return; }\n"
assert t.count(old) == 1, t.count(old)
t = t.replace(old, old + "\tif (!piano_delay_ready) { return; }\n", 1)
open("/private/tmp/mkpaclr131.py", "w", newline="\n").write(t)
print("wrote mkpaclr131.py")