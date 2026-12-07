import pathlib
src = pathlib.Path("/private/tmp/corecrypto-instr48.py").read_text()
out = src.replace("piano-corecrypto-instr48", "piano-corecrypto-instr143")
assert "piano-corecrypto-instr143" in out
old = "(out/'ccdigest_update.c').write_text(upd)"
assert out.count(old) == 1
new = (
    r"""_ping = '    { extern void piano_watchdog_ping(void); static unsigned piano_hp; if (((++piano_hp) & 0x3ffu) == 0u) { piano_watchdog_ping(); } }\n'"""
    "\n"
    r"""upd = upd.replace('di->compress(', _ping + 'di->compress(')"""
    "\n" + old
)
out = out.replace(old, new, 1)
pathlib.Path("/private/tmp/corecrypto-instr143.py").write_text(out)
print("wrote corecrypto-instr143.py")