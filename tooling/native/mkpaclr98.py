import pathlib
src = pathlib.Path("/private/tmp/paclr95-build.py").read_text()
src = src.replace('/private/tmp/piano-paclr95', '/private/tmp/piano-paclr98')
marker = "objs = [build("
assert src.count(marker) == 1
patch = '''_iso = (dst / "IOService.cpp").read_text()
_old = "\\t\\t\\t\\t\\tif (!matchDeferred) {\\n"
assert _iso.count(_old) == 1, _iso.count(_old)
_new = (
 "\\t\\t\\t\\t\\t/* piano-ufs98: a driver that waits for IOBSD from start() cannot be started by\\n"
 "\\t\\t\\t\\t\\t * the IOResources match that will publish it: bsd_autoconf publishes IOBSD only\\n"
 "\\t\\t\\t\\t\\t * after this match returns, and here the match runs on the bsd_init thread, so\\n"
 "\\t\\t\\t\\t\\t * IOHDIXController::start parks the boot. Leave it unstarted; the IOBSD\\n"
 "\\t\\t\\t\\t\\t * publishResource() registers IOResources again and starts it then. */\\n"
 "\\t\\t\\t\\t\\tbool pianoDeferBSD = false;\\n"
 "\\t\\t\\t\\t\\tif ((this == gIOResources) && !getProperty(gIOBSDKey)) {\\n"
 "\\t\\t\\t\\t\\t\\tconst char *pianoClass = inst->getMetaClass()->getClassName();\\n"
 "\\t\\t\\t\\t\\t\\tif (pianoClass && !strcmp(pianoClass, \\"IOHDIXController\\")) pianoDeferBSD = true;\\n"
 "\\t\\t\\t\\t\\t}\\n"
 "\\t\\t\\t\\t\\tif (pianoDeferBSD) IOLog(\\"piano:cfg defer IOHDIXController until IOBSD\\\\n\\");\\n"
 "\\t\\t\\t\\t\\tif (!matchDeferred && !pianoDeferBSD) {\\n")
_iso = _iso.replace(_old, _new, 1)
(dst / "IOService.cpp").write_text(_iso)
print("ufs98 defer IOHDIX until IOBSD installed")

'''
src = src.replace(marker, patch + marker, 1)
pathlib.Path("/private/tmp/paclr98-build.py").write_text(src)
print("wrote paclr98-build.py", len(src))
