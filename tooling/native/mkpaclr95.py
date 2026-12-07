import pathlib
s = pathlib.Path('/private/tmp/paclr94-build.py').read_text()
s = s.replace('/private/tmp/piano-paclr94', '/private/tmp/piano-paclr95')
s = s.replace("'paclr94 gic patch'", "'paclr95 mapper patch'")
step = r"""
_sh = (root / "src/iokit/Kernel/IOStartIOKit.cpp").read_text()
_inc = "#include <IOKit/IOPlatformExpert.h>\n"
assert _sh.count(_inc) == 1
_sh = _sh.replace(_inc, _inc + "#include <IOKit/IOMapper.h>\n", 1)
_sh += r'''
/*
 * Bring-up: no IOPlatformExpert driver matches before the root filesystem
 * exists, so IOPlatformExpert::start() never publishes the system mapper
 * state and IOMapper::waitForSystemMapper() blocks skywalk_init forever.
 * Publish the same decision start() would make from the root device-tree
 * property, after recording the observation.
 */
extern "C" void piano_pstore_hex(const char *, unsigned long long);
extern "C" void
piano_publish_system_mapper(void)
{
	uintptr_t state = (uintptr_t) IOMapper::gSystem;
	bool present = (gRootNub != NULL) &&
	    (gRootNub->getProperty(kIOPlatformMapperPresentKey) != NULL);
	piano_pstore_hex("MAPG0", (unsigned long long) state);
	piano_pstore_hex("MAPP", present ? 1 : 0);
	if ((state <= 3) && !present) {
		IOMapper::gSystem = (IOMapper *) (uintptr_t) 0;
		piano_pstore_hex("MAPG1", (unsigned long long) (uintptr_t) IOMapper::gSystem);
	}
}
'''
(dst / "IOStartIOKit.cpp").write_text(_sh)

_s8 = (dst / "startup.c").read_text()
_old8 = "\tbsd_init();\n"
assert _s8.count(_old8) == 1, _s8.count(_old8)
_s8 = _s8.replace(_old8,
    "\textern void piano_publish_system_mapper(void);\n"
    "\tpiano_publish_system_mapper();\n"
    "\tpiano_pstore_hex(\"MAPOK\", 1);\n" + _old8, 1)
(dst / "startup.c").write_text(_s8)
print("ufs95 mapper publish installed")
"""
anchor = 'print("ufs94 publish max_cpus installed")\n'
assert s.count(anchor) == 1
s = s.replace(anchor, anchor + step, 1)
oldi = "    if suffix.endswith('/iokit/Kernel/IOService.cpp'):" + chr(10) + "        out.append('-I' + str(root / 'src/iokit/Kernel'))" + chr(10)
assert s.count(oldi) == 1, s.count(oldi)
s = s.replace(oldi, oldi + "    if suffix.endswith('/iokit/Kernel/IOStartIOKit.cpp'):" + chr(10) + "        out.append('-I' + str(root / 'src/iokit/Kernel'))" + chr(10), 1)
oldb = "build('/osfmk/kern/startup.c')]"
assert s.count(oldb) == 1
s = s.replace(oldb, "build('/osfmk/kern/startup.c'), build('/iokit/Kernel/IOStartIOKit.cpp')]", 1)
pathlib.Path('/private/tmp/paclr95-build.py').write_text(s)
print('wrote paclr95-build.py', len(s))




