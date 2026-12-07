import pathlib
src = pathlib.Path("/private/tmp/corecrypto-instr144.py").read_text()
out = src.replace("piano-corecrypto-instr144", "piano-corecrypto-instr145")
old = r"""_ping = '    { extern void piano_watchdog_ping(void); extern int printf(const char *, ...); static unsigned piano_hp; if (piano_hp < 3u) { piano_hp++; printf("piano: cc-upd %u\\n", piano_hp); } else if (((++piano_hp) & 0x3fu) == 0u) { piano_watchdog_ping(); } }\n'"""
assert out.count(old) == 1, out.count(old)
new = r"""_ping = '    { extern void piano_watchdog_ping(void); extern _Bool piano_watchdog_enabled(void); extern int printf(const char *, ...); static unsigned piano_hp; static int piano_hp_wdt = -1; piano_hp++; if (piano_hp <= 3u) { printf("piano: cc-upd %u\\n", piano_hp); } if ((piano_hp & 0x3fu) == 0u) { if (piano_hp_wdt < 0) { piano_hp_wdt = piano_watchdog_enabled() ? 1 : 0; printf("piano: cc-ping first wdt=%d\\n", piano_hp_wdt); } piano_watchdog_ping(); } if ((piano_hp & 0xffffu) == 0u) { printf("piano: cc-hash %u\\n", piano_hp); } }\n'"""
out = out.replace(old, new, 1)
pathlib.Path("/private/tmp/corecrypto-instr145.py").write_text(out)
print("wrote corecrypto-instr145.py")