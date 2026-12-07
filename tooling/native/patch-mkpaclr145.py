import pathlib
src = pathlib.Path("/private/tmp/mkpaclr144.py").read_text()
out = src.replace("piano-paclr144", "piano-paclr145").replace("piano-corecrypto-instr144", "piano-corecrypto-instr145")
assert out.count("piano-paclr145") == 1
assert out.count("piano-corecrypto-instr145") == 1
pathlib.Path("/private/tmp/mkpaclr145.py").write_text(out)
print("wrote mkpaclr145.py")