# Retired host tests

`StartupDiskEsp.cpp` is the spec for a start-of-boot reader that finds the Data store by GPT partition
name on the ESP and reads a config file off it with `package/PianoPower/FatVolume.c`, so the store and
root window would not have to come off the command line (the intent of 7b65c8c8 "args-unit: the Data
store leaves the command line - derived from the GPT by name").

The class itself was never committed. `git log --all -- ''*StartupDiskEsp''` shows one commit, which added
only this test; `package/NativeUfs/StartupDiskEsp.h` does not exist in any revision of either lineage, so
the test has never compiled, and `tooling/k27/build-native-ufs.sh` still listed the equally nonexistent
`package/NativeUfs/StartupDiskEsp.cpp` - which is what `scripts/ci/test-repo-manifests.py`
(`validate_kext_build`) failed on. Upstream main (1bcbbfaa) carries the same dead reference.

Nothing in `package/NativeUfs` referenced the class, so the driver build was unaffected; the source line
is gone and the test stays here as the specification for whoever implements it. It is not run: it needs a
header that does not exist yet.