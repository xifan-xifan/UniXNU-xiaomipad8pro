import pathlib
src = pathlib.Path("/private/tmp/corecrypto-instr143.py").read_text()
out = src.replace("piano-corecrypto-instr143", "piano-corecrypto-instr144")
old = r"""_ping = '    { extern void piano_watchdog_ping(void); static unsigned piano_hp; if (((++piano_hp) & 0x3ffu) == 0u) { piano_watchdog_ping(); } }\n'"""
assert out.count(old) == 1, out.count(old)
new = r"""_ping = '    { extern void piano_watchdog_ping(void); extern int printf(const char *, ...); static unsigned piano_hp; if (piano_hp < 3u) { piano_hp++; printf("piano: cc-upd %u\\n", piano_hp); } else if (((++piano_hp) & 0x3fu) == 0u) { piano_watchdog_ping(); } }\n'"""
out = out.replace(old, new, 1)
pathlib.Path("/private/tmp/corecrypto-instr144.py").write_text(out)
print("wrote corecrypto-instr144.py")