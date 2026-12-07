import pathlib
src = pathlib.Path("/private/tmp/mkpaclr143.py").read_text()
out = src.replace("piano-paclr143", "piano-paclr144").replace("piano-corecrypto-instr143", "piano-corecrypto-instr144")
assert out.count("piano-paclr144") == 1
assert out.count("piano-corecrypto-instr144") == 1
pathlib.Path("/private/tmp/mkpaclr144.py").write_text(out)
print("wrote mkpaclr144.py")