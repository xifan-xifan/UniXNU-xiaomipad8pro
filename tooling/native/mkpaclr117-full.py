import json, pathlib, shutil, subprocess, hashlib, sys

root = pathlib.Path("/private/tmp/piano-k27-independent.zbovHflG")

src = pathlib.Path("/private/tmp/piano-paclr26")

dst = pathlib.Path("/private/tmp/piano-paclr117")

if dst.exists(): shutil.rmtree(dst)

shutil.copytree(src, dst)

for keep in ("cswitch.o", "kern_newsysctl.o"):

    shutil.copy2(src / keep, dst / keep)

# Parameterize the fixup walker so a static MH_EXECUTE kernel can supply the

# real runtime slide and a text-relative cache-level-0 base.

hsrc = (root / "src/osfmk/mach/dyld_kernel_fixups.h").read_text()

h = hsrc

oldcache = """	if (pointer.addrDiv) {

		if (discriminator) {

			/* ptrauth_blend_discriminator(): only the low 16 bits of

			 * (slot address + integer) reach the PAC modifier register. */

			discriminator = (uint64_t)(uintptr_t)loc + discriminator;

		} else {

			discriminator = (uint64_t)(uintptr_t)loc;

		}

	}

"""

newcache = """	if (pointer.addrDiv) {

		if (discriminator) {

			discriminator = ((uint64_t)(uintptr_t)loc & 0x0000ffffffffffffULL) |

			    ((discriminator & 0xffffULL) << 48);

		} else {

			discriminator = (uint64_t)(uintptr_t)loc;

		}

	}

"""

assert h.count(oldcache) == 1, h.count(oldcache)

h = h.replace(oldcache, newcache, 1)

h = h.replace("kernel_collection_slide_impl(const struct mach_header_64* mh, const void* basePointers[KCNumKinds]);",

              "kernel_collection_slide_impl(const struct mach_header_64* mh, const void* basePointers[KCNumKinds], uintptr_t slide_override, int override_slide);", 1)

h = h.replace("kernel_collection_slide(const struct mach_header_64* mh, const void* basePointers[KCNumKinds])\n{",

              "kernel_collection_slide(const struct mach_header_64* mh, const void* basePointers[KCNumKinds], uintptr_t slide_override, int override_slide)\n{", 1)

h = h.replace("\tdefault:\n\t\tdyldLogFunc(\"unsupported pointer chain format: 0x%04X\", segInfo->pointer_format);",

    "\tcase DYLD_CHAINED_PTR_ARM64E_KERNEL: {\n"

    "\t\tconst void* baseAddress = basePointers[0];\n"

    "\t\tpiano_88_seen++;\n"

    "\t\tif (baseAddress == 0) {\n"

    "\t\t\tpiano_88_stop = 1;\n"

    "\t\t\tpiano_88_stopva = (unsigned long long)(uintptr_t)fixupLoc;\n"

    "\t\t\t*stop = 1;\n"

    "\t\t\treturn;\n"

    "\t\t}\n"

    "\t\tuint64_t raw = fixupLoc->raw64;\n"

    "\t\tuintptr_t slidValue;\n"

    "\t\tif (raw & (1ULL << 63)) {\n"

    "\t\t\tuint64_t target = raw & 0xffffffffULL;\n"

    "\t\t\tuint64_t discriminator = (raw >> 32) & 0xffff;\n"

    "\t\t\tunsigned key = (unsigned)((raw >> 49) & 3);\n"

    "\t\t\tif ((raw >> 48) & 1) {\n"

    "\t\t\t\tif (discriminator) {\n"

    "\t\t\t\t\tdiscriminator = ((uint64_t)(uintptr_t)fixupLoc & 0x0000ffffffffffffULL) | ((discriminator & 0xffffULL) << 48);\n"

    "\t\t\t\t} else {\n"

    "\t\t\t\t\tdiscriminator = (uint64_t)(uintptr_t)fixupLoc;\n"

    "\t\t\t\t}\n"

    "\t\t\t}\n"

    "\t\t\tslidValue = piano_pac_sign((uint64_t)baseAddress + target, discriminator, key);\n"

    "\t\t} else {\n"

    "\t\t\tslidValue = (uintptr_t)baseAddress + (raw & ((1ULL << 43) - 1));\n"

    "\t\t}\n"

    "\t\tfixupLoc->raw64 = slidValue;\n"

    "\t\tpiano_88_fixed++;\n"

    "\t\tbreak;\n"

    "\t}\n"

    "\tdefault:\n\t\tdyldLogFunc(\"unsupported pointer chain format: 0x%04X\", segInfo->pointer_format);", 1)

h = h.replace("piano_88_rc = kernel_collection_slide_impl(mh, basePointers);",

              "piano_88_rc = kernel_collection_slide_impl(mh, basePointers, slide_override, override_slide);", 1)

h = h.replace("kernel_collection_slide_impl(const struct mach_header_64* mh, const void* basePointers[KCNumKinds])\n{",

              "kernel_collection_slide_impl(const struct mach_header_64* mh, const void* basePointers[KCNumKinds], uintptr_t slide_override, int override_slide)\n{", 1)

h = h.replace("uintptr_t slide = (uintptr_t)mh - (uintptr_t)textVMAddr;",

              "uintptr_t slide = override_slide ? slide_override : ((uintptr_t)mh - (uintptr_t)textVMAddr);", 1)

needle = "\tint stopped = 0;\n\tfor (uint32_t segIndex = 0;"

assert h.count(needle) == 1

repl = """\tint stopped = 0;

\tconst void *effectiveBasePointers[KCNumKinds];

\tfor (uint32_t k = 0; k < KCNumKinds; k++) {

\t\teffectiveBasePointers[k] = basePointers[k];

\t}

\tif (override_slide && effectiveBasePointers[0] != 0) {

\t\teffectiveBasePointers[0] = (const void *)(uintptr_t)(textVMAddr + slide);

\t}

\tfor (uint32_t segIndex = 0;"""

h = h.replace(needle, repl, 1)

h = h.replace("\t\t\tdefault:\n\t\t\t\tdyldLogFunc(\"unknown pointer format 0x%04X\", segInfo->pointer_format);",

    "\t\t\tcase DYLD_CHAINED_PTR_ARM64E_KERNEL:\n"

    "\t\t\t\tif (((chainContent.raw64 >> 51) & 0x7ff) == 0) {\n"

    "\t\t\t\t\tchainEnd = 1;\n"

    "\t\t\t\t} else {\n"

    "\t\t\t\t\tchain = (union ChainedFixupPointerOnDisk*)((uintptr_t)chain + ((chainContent.raw64 >> 51) & 0x7ff) * 4);\n"

    "\t\t\t\t}\n"

    "\t\t\t\tbreak;\n"

    "\t\t\tdefault:\n\t\t\t\tdyldLogFunc(\"unknown pointer format 0x%04X\", segInfo->pointer_format);", 1)

h = h.replace("walk_chain(mh, segInfo, pageIndex, offsetInPage, slide, basePointers)",

              "walk_chain(mh, segInfo, pageIndex, offsetInPage, slide, effectiveBasePointers)", 1)

(dst / "override/mach").mkdir(parents=True, exist_ok=True)

(dst / "override/mach/dyld_kernel_fixups.h").write_text(h)

# Rebuild arm_init with the new wrapper signature.

asrc = (root / "src/osfmk/arm/arm_init.c").read_text()

for old, new in (("0x8c", "0x76"), ("0x8d", "0x77"),

                 ("0x8e", "0x78"), ("0x8f", "0x79")):

    asrc = asrc.replace("piano_dbg_kv(" + old + ",", "piano_dbg_kv(" + new + ",")

needle2 = """\t\tif (static_kernelcache) {

\t\t\trebase_threaded_starts( &__thread_starts_sect_start[0],

\t\t\t    &__thread_starts_sect_end[0],

\t\t\t    (uintptr_t)k_mh, (uintptr_t)k_mh - slide, slide);

\t\t}

"""

assert asrc.count(needle2) == 1

repl2 = """\t\tif (static_kernelcache) {

\t\t\trebase_threaded_starts( &__thread_starts_sect_start[0],

\t\t\t    &__thread_starts_sect_end[0],

\t\t\t    (uintptr_t)k_mh, (uintptr_t)k_mh - slide, slide);

\t\t} else {

\t\t\t/* paclr20: chained-fixup image with an empty __thread_starts. */

\t\t\tconst void *collection_base_pointers[KCNumKinds] = {[0] = k_mh};

\t\t\tkernel_collection_slide((struct mach_header_64 *)k_mh,

\t\t\t    collection_base_pointers, slide, 1);

\t\t\textern unsigned long long piano_g_seen, piano_g_fixed, piano_g_stop, piano_g_rc;

\t\t\textern void piano_dbg_kv(uint32_t, uint64_t);

\t\t\tpiano_dbg_kv(0x8c, (0x8cull << 56) | (piano_g_seen & 0xffffffffull));

\t\t\tpiano_dbg_kv(0x8d, (0x8dull << 56) | (piano_g_fixed & 0xffffffffull));

\t\t\t

\t\t\tpiano_dbg_kv(0x8e, (0x8eull << 56) | (piano_g_stop & 0xffffull));

\t\t\tpiano_dbg_kv(0x8f, (0x8full << 56) | (piano_g_rc & 0xffffull));

\t\t}

"""

asrc = asrc.replace(needle2, repl2, 1)

# The fileset call uses the same wrapper and keeps its original computation.

asrc = asrc.replace("kernel_collection_slide((struct mach_header_64 *)kc_mh, collection_base_pointers);",

                    "kernel_collection_slide((struct mach_header_64 *)kc_mh, collection_base_pointers, 0, 0);", 1)

asrc = asrc.replace("kernel_collection_slide((struct mach_header_64 *)akc_mh, collection_base_pointers);",

                    "kernel_collection_slide((struct mach_header_64 *)akc_mh, collection_base_pointers, 0, 0);", 1)

_inj1 = "\t\tpiano_tr(0x2224, 0xdead0001ull);   /* probe88: static-kernelcache path (no chained fixups) */\n"

assert asrc.count(_inj1) == 1, asrc.count(_inj1)

asrc = asrc.replace(_inj1, _inj1 + "\t\textern void piano_dbg_kv(uint32_t, uint64_t);\n\t\tpiano_dbg_kv(0x8a, 0x8a01);\n", 1)

_inj2 = "\t\tstatic_kernelcache = &__thread_starts_sect_end[0] != &__thread_starts_sect_start[0];\n"

assert asrc.count(_inj2) == 1, asrc.count(_inj2)

asrc = asrc.replace(_inj2, _inj2 + "\t\tpiano_dbg_kv(0x8b, static_kernelcache ? 0x8b02ull : 0x8b01ull);\n", 1)



_f1 = "\t\tpiano_tr(0x2222, (unsigned long long)slide);"

assert asrc.count(_f1) == 1, asrc.count(_f1)

asrc = asrc.replace(_f1, _f1 + "\n\t\tpiano_dbg_kv(0x8a, 0x8a01);", 1)

_f2 = "\t\tkernel_collection_slide((struct mach_header_64 *)kc_mh, collection_base_pointers, 0, 0);"

assert asrc.count(_f2) == 1, asrc.count(_f2)

_cnt = ("\n\t\tpiano_dbg_kv(0x8c, (0x8cull << 56) | (piano_g_seen & 0xffffffffull));"

        "\n\t\tpiano_dbg_kv(0x8d, (0x8dull << 56) | (piano_g_fixed & 0xffffffffull));"

        "\n\t\tpiano_dbg_kv(0x8e, (0x8eull << 56) | (piano_g_stop & 0xffffull));"

        "\n\t\tpiano_dbg_kv(0x8f, (0x8full << 56) | (piano_g_rc & 0xffffull));")

asrc = asrc.replace(_f2, _f2 + _cnt, 1)

_f3 = "\tif (kernel_mach_header_is_in_fileset(k_mh)) {"

assert asrc.count(_f3) == 1, asrc.count(_f3)

asrc = asrc.replace(_f3, "\textern unsigned long long piano_g_seen, piano_g_fixed, piano_g_stop, piano_g_rc;\n\textern void piano_dbg_kv(uint32_t, uint64_t);\n\tpiano_dbg_kv(0x8b, 0x8b03);\n" + _f3, 1)

(dst / "arm_init.c").write_text(asrc)

# paclr29: capture the first kernel synchronous fault as well as the last one.

ssrc = (root / "src/osfmk/arm64/sleh.c").read_text()

_old_fault = """\t\t\t\tpiano_dbg_kv(0x6c, n);

\t\t\t}

\t\t}

\t}

"""

_new_fault = """\t\t\t\tpiano_dbg_kv(0x6c, n);

\t\t\t}

\t\t\textern void piano_dbg_kv(unsigned int, unsigned long long);

\t\t\tif (n == 0ull) {

\t\t\t\tpiano_dbg_kv(0x7b, (unsigned long long)esr);

\t\t\t\tpiano_dbg_kv(0x7c, (unsigned long long)far);

\t\t\t\tpiano_dbg_kv(0x7d, (unsigned long long)p91->pc);

\t\t\t\tpiano_dbg_kv(0x7e, (unsigned long long)p91->x[16]);

\t\t\t\tpiano_dbg_kv(0x7f, (unsigned long long)p91->x[17]);

\t\t\t}

\t\t}

\t}

"""

assert ssrc.count(_old_fault) == 1, ssrc.count(_old_fault)

ssrc = ssrc.replace(_old_fault, _new_fault, 1)

(dst / "sleh.c").write_text(ssrc)

_ss2 = (dst / "sleh.c").read_text()

_a2 = "\tsleh_interrupt_handler_prologue(state, DBG_INTR_TYPE_OTHER);\n"

assert _ss2.count(_a2) == 1, _ss2.count(_a2)

_irq = ("\tsleh_interrupt_handler_prologue(state, DBG_INTR_TYPE_OTHER);\n"

 "\t{\n"

 "\t\tuint64_t _iar = __builtin_arm_rsr64(\"S3_0_C12_C12_0\");\n"

 "\t\tif ((_iar & 0xffffffu) == 27u) {\n"

 "\t\t\tcpu_data_t *_cdp = getCpuDatap();\n"

 "\t\t\t_cdp->cpu_decrementer = -1;\n"

 "\t\t\t__builtin_arm_wsr64(\"CNTV_CTL_EL0\", 2);\n"

 "\t\t\t__builtin_arm_isb(ISB_SY);\n"

 "\t\t\tml_interrupt_masked_debug_start(rtclock_intr, DBG_INTR_TYPE_TIMER);\n"

 "\t\t\trtclock_intr(TRUE);\n"

 "\t\t\tml_interrupt_masked_debug_end();\n"

 "\t\t\t__builtin_arm_wsr64(\"S3_0_C12_C12_1\", _iar);\n"

 "\t\t\t__builtin_arm_isb(ISB_SY);\n"

 "\t\t\tsleh_interrupt_handler_epilogue();\n"

 "\t\t\treturn;\n"

 "\t\t}\n"

 "\t}\n")

_ss2 = _ss2.replace(_a2, _irq, 1)

(dst / "sleh.c").write_text(_ss2)

print("ufs117 poll and advance rtclock with irq masked", len(_ss2))

cc = root / "frozen/inputs/build/xnu/ios-obj/DEVELOPMENT_ARM64_BCM2837/compile_commands.json"

entries = {}

for line in cc.read_text().splitlines():

    line = line.strip().rstrip(',')

    if not line: continue

    try: e = json.loads(line)

    except Exception: continue

    entries[e['file']] = e

kasan = root / "frozen/inputs/build/xnu/ios-obj/san/kasan-denylist-arm64"

def build(suffix):

    entry = None

    for f, e in entries.items():

        if f.endswith(suffix): entry = e; break

    assert entry is not None, suffix

    dirc = pathlib.Path(entry['directory'].replace("/root/piano-native/xnu-k27-final", str(root / "src")).replace("/root/piano-native/UniXNU/out/piano/macos-27.3-26C5035r/piano_macos/tree/build/xnu/ios-obj", str(root / "frozen/inputs/build/xnu/ios-obj")).replace("/root/piano-native/UniXNU/out/piano/macos-27.3-26C5035r/piano_macos/tree/.cache/fakeroot", str(root / "frozen/inputs/.cache/fakeroot")))

    meta2 = dirc / "meta_features.h"

    args = list(entry['arguments']); out = []; i = 0

    while i < len(args):

        a2 = args[i]

        a2 = a2.replace("/root/piano-native/xnu-k27-final", str(root / "src"))

        a2 = a2.replace("/root/piano-native/UniXNU/out/piano/macos-27.3-26C5035r/piano_macos/tree/build/xnu/ios-obj", str(root / "frozen/inputs/build/xnu/ios-obj"))

        a2 = a2.replace("/root/piano-native/UniXNU/out/piano/macos-27.3-26C5035r/piano_macos/tree/.cache/fakeroot", str(root / "frozen/inputs/.cache/fakeroot"))

        if a2 == "/usr/lib/llvm-18/bin/clang": a2 = "/Library/Developer/CommandLineTools/usr/bin/clang"

        if a2.startswith("-fsanitize-ignorelist=") and not kasan.exists(): i += 1; continue

        if a2 == "-include" and i + 1 < len(args) and args[i+1] == "meta_features.h":

            out.extend([a2, str(meta2)]); i += 2; continue

        out.append(a2); i += 1

    if suffix.endswith('IOKitBSDInit.cpp'):

        out = ['XNU_OWNER_BOOT_MANIFEST=1' if a2 == 'XNU_OWNER_BOOT_MANIFEST=0' else a2 for a2 in out]

    if suffix.endswith('/osfmk/arm64/machine_routines.c'):

        out.append('-DXNU_VM_GUEST=1')

    if suffix.endswith('/iokit/Kernel/IOService.cpp'):

        out.append('-I' + str(root / 'src/iokit/Kernel'))

    if suffix.endswith('/iokit/Kernel/IOStartIOKit.cpp'):

        out.append('-I' + str(root / 'src/iokit/Kernel'))

    base = pathlib.Path(suffix).name

    objname = pathlib.Path(suffix).stem + '.o'

    obj = dst / objname

    for j, a2 in enumerate(out):

        if a2.endswith(suffix): out[j] = str(dst / base)

        if a2.endswith('/'+objname) or a2 == objname or a2.startswith('/tmp/'+pathlib.Path(suffix).stem+'-'): out[j] = str(obj)

    out.insert(1, "-I" + str(dst / "override"))

    out.insert(1, "-I" + str(root / "src/osfmk/arm64"))

    out.insert(1, "-I" + str(root / "src/osfmk/corecrypto"))

    if "-o" in out:

        out[out.index("-o") + 1] = str(obj)

    else:

        for j, a2 in enumerate(out):

            if a2.startswith("-o") and len(a2) > 2:

                out[j] = "-o" + str(obj)

    r = subprocess.run(out, cwd=str(dirc), capture_output=True, text=True)

    print("compile", base, "rc", r.returncode)

    if r.stderr: print(r.stderr[-9000:])

    if r.returncode: sys.exit(1)

    assert obj.exists(), (obj, out[-4:])

    return obj







nsrc = (root / "src/bsd/kern/kern_newsysctl.c").read_text()

_dec = "\textern void piano_dbg_kv(unsigned int, unsigned long long);\n"

def _p(text, anchor, code, after):

    assert text.count(anchor) == 1, (anchor, text.count(anchor))

    call = "\tpiano_dbg_kv(0x%02x, 0x%02x01ull);\n" % (code, code)

    return text.replace(anchor, anchor + ("\n" + call if after else call), 1)

_a = "__startup_func\nvoid\nsysctl_register_oid_early(struct sysctl_oid *oidp)\n{\n"

assert nsrc.count(_a) == 1

nsrc = nsrc.replace(_a, _a + _dec

    + "\tpiano_dbg_kv(0xb1, 0xb101ull);\n"

    + "\tpiano_dbg_kv(0xba, (unsigned long long)(long long)oidp->oid_number);\n"

    + "\tpiano_dbg_kv(0xbb, (unsigned long long)oidp->oid_kind);\n", 1)

nsrc = _p(nsrc, "\tassert(startup_phase < STARTUP_SUB_SYSCTL);\n", 0xb2, True)

_a3 = "\tsysctl_register_oid_locked(oidp, oidp);\n}"

assert nsrc.count(_a3) == 1

nsrc = nsrc.replace(_a3, "\tpiano_dbg_kv(0xb3, 0xb301ull);\n" + _a3, 1)

_b = "static void\nsysctl_register_oid_locked(struct sysctl_oid *new_oidp,\n    struct sysctl_oid *oidp)\n{\n"

assert nsrc.count(_b) == 1

nsrc = nsrc.replace(_b, _b + _dec + "\tpiano_dbg_kv(0xb4, 0xb401ull);\n", 1)

_c = "\tp = SLIST_FIRST(parent);\n"

assert nsrc.count(_c) == 1

nsrc = nsrc.replace(_c, _c

    + "\tpiano_dbg_kv(0xb5, (unsigned long long)(uintptr_t)parent);\n"

    + "\tpiano_dbg_kv(0xb6, (unsigned long long)(uintptr_t)p);\n"

    + "\tpiano_dbg_kv(0xb7, p ? (unsigned long long)(long long)p->oid_number : 0xdeadull);\n", 1)

_d = "\t\tint n = OID_AUTO_START;\n"

assert nsrc.count(_d) == 1

nsrc = nsrc.replace(_d, _d + "\t\tuint32_t piano_c1 = 0, piano_c2 = 0;\n", 1)

_e = "\t\tSLIST_FOREACH_PREVPTR(p, prevp, parent, oid_link) {\n\t\t\tif (p->oid_number >= n) {\n"

assert nsrc.count(_e) == 1, nsrc.count(_e)

nsrc = nsrc.replace(_e, "\t\tSLIST_FOREACH_PREVPTR(p, prevp, parent, oid_link) {\n\t\t\tpiano_c1++;\n\t\t\tif (p->oid_number >= n) {\n", 1)

_f = "\t\tif (parent_rw) {\n\t\t\tSLIST_FOREACH_PREVPTR(p, prevp, parent_rw, oid_link) {\n\t\t\t\tif (p->oid_number >= n) {\n"

assert nsrc.count(_f) == 1, nsrc.count(_f)

nsrc = nsrc.replace(_f, "\t\tpiano_dbg_kv(0xb8, piano_c1);\n" + _f.replace("\t\t\t\tif (p->oid_number >= n) {\n", "\t\t\t\tpiano_c2++;\n\t\t\t\tif (p->oid_number >= n) {\n"), 1)

_g = "\t} else {\n\t\t/*\n\t\t * Insert the oid into the parent's list in order.\n"

assert nsrc.count(_g) == 1, nsrc.count(_g)

nsrc = nsrc.replace(_g, "\tpiano_dbg_kv(0xb9, piano_c2);\n" + _g, 1)

_h = "SLIST_NEXT(oidp, oid_link) = *prevp;\n\t*prevp = oidp;\n}"

assert nsrc.count(_h) == 1, nsrc.count(_h)

nsrc = nsrc.replace(_h, "SLIST_NEXT(oidp, oid_link) = *prevp;\n\t*prevp = oidp;\n\tpiano_dbg_kv(0xca, 0xca01ull);\n}", 1)

for old, new in (("0xb1", "0x61"), ("0xb2", "0x62"), ("0xb3", "0x63"),

                 ("0xb4", "0x64"), ("0xb5", "0x65"), ("0xb6", "0x66"),

                 ("0xb7", "0x67"), ("0xb8", "0x68"), ("0xb9", "0x69"),

                 ("0xba", "0x6a"), ("0xbb", "0x6b"), ("0xca", "0x6c")):

    nsrc = nsrc.replace("piano_dbg_kv(" + old + ",", "piano_dbg_kv(" + new + ",")

(dst / "kern_newsysctl.c").write_text(nsrc)

# paclr30: split OSRuntimeInitializeCPP from the kext start function and

# write a distinct value into the pe_init-owned slot.  c8 changes from

# 0xc800... at pe_init to 0xc8<result> here only if execution gets here.

ksrc = (root / "src/libkern/c++/OSKext.cpp").read_text()

_k1 = "\tresult = OSRuntimeInitializeCPP(this);\n"

assert ksrc.count(_k1) == 1, ksrc.count(_k1)

ksrc = ksrc.replace(_k1, _k1 + "\tpiano_dbg_kv(0xc8, (0xc8ull << 56) | 0x02ull | ((uint64_t)piano_start_n << 8) | ((uint64_t)result << 32));\n", 1)

_ks = "\tflags.starting = 1;\n"

assert ksrc.count(_ks) == 1, ksrc.count(_ks)

ksrc = ksrc.replace(_ks, "\tstatic unsigned piano_start_n;\n\tflags.starting = 1;\n\tpiano_dbg_kv(0xc8, (0xc8ull << 56) | 0x01ull | ((uint64_t)piano_start_n << 8));\n\tpiano_start_n++;\n", 1)

_k2 = "\t\tpiano_dbg_kv(0xc1, (uint64_t)(uintptr_t)startfunc);   /* probe93: startfunc VA */\n"

assert ksrc.count(_k2) == 1, ksrc.count(_k2)

ksrc = ksrc.replace(_k2, _k2 + "\t\tpiano_dbg_kv(0xc9, (uint64_t)(uintptr_t)startfunc);\n", 1)



# paclr31: stage OSRuntimeInitializeCPP itself.  c9/ca carry the code in the

# top byte so a stale value from an older image cannot be mistaken for a

# fresh one.  OSKext::start overwrites c9 with the raw startfunc later.

rsrc = (root / "src/libkern/c++/OSRuntime.cpp").read_text()

_a0 = "{\n\tkern_return_t              result          = KMOD_RETURN_FAILURE;\n"

assert rsrc.count(_a0) == 1, rsrc.count(_a0)

rsrc = rsrc.replace("kern_return_t\nOSRuntimeInitializeCPP(", "extern \"C\" void piano_dbg_kv(unsigned int, unsigned long long);\n\nkern_return_t\nOSRuntimeInitializeCPP(", 1)

rsrc = rsrc.replace(_a0, "{\n\tunsigned int piano_seg_n = 0;\n\tpiano_dbg_kv(0xc9, (0xc9ull << 56) | 0x01ull);\n\tkern_return_t              result          = KMOD_RETURN_FAILURE;\n", 1)

_a1 = "\t/* Tell the meta class system that we are starting the load\n\t */\n\tmetaHandle = OSMetaClass::preModLoad(kmodInfo->name);\n"

assert rsrc.count(_a1) == 1, rsrc.count(_a1)

rsrc = rsrc.replace(_a1, _a1 + "\tpiano_dbg_kv(0xc9, (0xc9ull << 56) | 0x02ull);\n", 1)

_a2 = "\t\tfailure_segment = segment;\n"

assert rsrc.count(_a2) == 1, rsrc.count(_a2)

rsrc = rsrc.replace(_a2, "\t\tfailure_segment = segment;\n\t\tpiano_dbg_kv(0xca, (0xcaull << 56) | ((uint64_t)piano_seg_n << 16) | (uint64_t)load_success);\n\t\tpiano_seg_n++;\n", 1)

_a3 = "\tresult = OSMetaClass::postModLoad(metaHandle);\n"

assert rsrc.count(_a3) == 1, rsrc.count(_a3)

rsrc = rsrc.replace(_a3, "\tpiano_dbg_kv(0xc9, (0xc9ull << 56) | 0x04ull | ((uint64_t)load_success << 8) | ((uint64_t)piano_seg_n << 16));\n" + _a3 + "\tpiano_dbg_kv(0xc9, (0xc9ull << 56) | 0x05ull | ((uint64_t)result << 8));\n", 1)

(dst / "OSRuntime.cpp").write_text(rsrc)

(dst / "OSKext.cpp").write_text(ksrc)

# paclr33: on this iBoot the Stage 2 version array is not NUL-terminated, so the

# plain %s print spews unrelated memory at 115200 baud and the boot looks hung.

psrc = (root / "src/pexpert/arm/pe_init.c").read_text()

_p0 = '\tprintf("iBoot Stage 2 version: %s\\n", iBoot_Stage_2_version);'

assert psrc.count(_p0) == 1, psrc.count(_p0)

psrc = psrc.replace(_p0, '\tprintf("iBoot Stage 2 version: %.64s\\n", iBoot_Stage_2_version);', 1)

_p1 = '\tpiano_dbg_kv(0x82, 0x8200);   /* probe50: before pe_prepare_images */'

assert psrc.count(_p1) == 1, psrc.count(_p1)

psrc = psrc.replace(_p1, '\tpiano_dbg_kv(0x8a, 0x8a00000000000033ull);   /* paclr33: memory-map block done */\n' + _p1, 1)

(dst / "pe_init.c").write_text(psrc)



# paclr34: clear the stage table on every boot and turn 0x8a into a single

# monotonically increasing stage counter inside PE_init_iokit.

csrc = (src / "serial_console.c").read_text()

csrc = csrc.replace("/* 0084: called from the first post-MMU slot; the header is stale DRAM. */", "extern volatile uint8_t piano_stage_slots[192][32];\n/* 0084: called from the first post-MMU slot; the header is stale DRAM. */", 1)

_c0 = """\tfor (int i = 0; i < 4; i++) {

\t\th[i] = 0;

\t}

\t\tpiano_dbg_dcflush(piano_log_area, PIANO_LOG_HDR);

"""

assert csrc.count(_c0) == 1, csrc.count(_c0)

_c1 = """\tfor (int i = 0; i < 4; i++) {

\t\th[i] = 0;

\t}

\t/* paclr34: start every boot with an empty stage table. */

\tfor (int i = 0x10; i <= 0xca; i++) {

\t\tvolatile uint64_t *s = (volatile uint64_t *)&piano_stage_slots[i - 0x0b][0];

\t\tfor (int j = 0; j < 4; j++) {

\t\t\ts[j] = 0;

\t\t}

\t}

\tpiano_dbg_dcflush(&piano_stage_slots[0x10 - 0x0b][0], (0xca - 0x10 + 1) * 32);

\t\tpiano_dbg_dcflush(piano_log_area, PIANO_LOG_HDR);

"""

csrc = csrc.replace(_c0, _c1, 1)

(dst / "serial_console.c").write_text(csrc)



psrc = (dst / "pe_init.c").read_text()

def _mark(stage):

    return '\tpiano_dbg_kv(0x8a, 0x8a00000000000033ull | 0x%02xull);\n' % stage

_pe = '\tpiano_dbg_kv(0x80, 0x8000);   /* probe50: after PE_init_printf */\n'

assert psrc.count(_pe) == 1

psrc = psrc.replace(_pe, _pe + _mark(1), 1)

_pv = '\tprintf("iBoot version: %s\\n", iBoot_version);\n'

assert psrc.count(_pv) == 1

psrc = psrc.replace(_pv, _pv + _mark(2), 1)

_ps = '\tprintf("iBoot Stage 2 version: %.64s\\n", iBoot_Stage_2_version);\n'

assert psrc.count(_ps) == 1

psrc = psrc.replace(_ps, _ps + _mark(3), 1)

_pl = '\tif (kSuccess == SecureDTLookupEntry(0, "/chosen/memory-map", &entry)) {\n'

assert psrc.count(_pl) == 1

psrc = psrc.replace(_pl, _mark(4) + _pl, 1)

_pc = '\t\tif (kSuccess == SecureDTGetProperty(entry, "BootCLUT", (void const **) &map, &size)) {\n'

assert psrc.count(_pc) == 1

psrc = psrc.replace(_pc, _mark(5) + _pc, 1)

_pf = '\t\tif (kSuccess == SecureDTGetProperty(entry, "Pict-FailedBoot", (void const **) &map, &size)) {\n'

assert psrc.count(_pf) == 1

psrc = psrc.replace(_pf, _mark(6) + _pf, 1)

_pq = '\tpiano_dbg_kv(0x82, 0x8200);   /* probe50: before pe_prepare_images */\n'

assert psrc.count(_pq) == 1

psrc = psrc.replace(_pq, _mark(7) + _pq, 1)

(dst / "pe_init.c").write_text(psrc)





# ---- paclr35: monotonic checkpoint ring ------------------------------------

sc = dst / "serial_console.c"

sct = sc.read_text()

ring = """/* paclr35: ordered checkpoints, entry = (seq << 32) | id */

volatile uint64_t piano_ckpt_ring[256] __attribute__((aligned(64)));

volatile uint64_t piano_ckpt_seq;

void

piano_dbg_ckpt(uint32_t id)

{

\tuint64_t s = ++piano_ckpt_seq;

\tvolatile uint64_t *p = (volatile uint64_t *)&piano_ckpt_ring[s & 0xff];

\t*p = (s << 32) | (uint64_t)id;

\tpiano_dbg_dcflush((const volatile void *)p, 8);

}



"""

a = "void\npiano_dbg_reset(void)"

assert sct.count(a) == 1

sct = sct.replace(a, ring + a, 1)

lines = sct.split("\n")

idx = [i for i, l in enumerate(lines) if "piano_dbg_dcflush(&piano_stage_slots[0x10" in l]

assert len(idx) == 1, len(idx)

lines[idx[0] + 1:idx[0] + 1] = [

    "\tpiano_ckpt_seq = 0;",

    "\tfor (int piano_ci = 0; piano_ci < 256; piano_ci++) {",

    "\t\tpiano_ckpt_ring[piano_ci] = 0;",

    "\t}",

    "\tpiano_dbg_dcflush(&piano_ckpt_ring[0], 2048);",

]

sc.write_text("\n".join(lines))



kc = dst / "OSKext.cpp"

kt = kc.read_text()

decl = "extern void piano_dbg_kv(uint32_t code, uint64_t v);   /* probe93: stage slots */"

assert kt.count(decl) == 1

kc.write_text(kt.replace(decl, decl + "\nextern void piano_dbg_ckpt(uint32_t id);", 1))



def _aftx(needle, texts):

    ls = kc.read_text().split("\n")

    hits = [i for i, l in enumerate(ls) if l == needle]

    assert len(hits) == 1, (needle, len(hits))

    ls[hits[0] + 1:hits[0] + 1] = texts

    kc.write_text("\n".join(ls))



def _aftx2(needle, texts):

    return _aft(needle, texts)



def _aft(needle, texts):

    ls = kc.read_text().split("\n")

    hits = [i for i, l in enumerate(ls) if needle in l]

    assert len(hits) == 1, (needle, len(hits))

    ls[hits[0] + 1:hits[0] + 1] = texts

    kc.write_text("\n".join(ls))



_aftx2("piano_p95(getIdentifierCString(), 0x30", ["\tpiano_dbg_ckpt(0x101);"])

_aft("piano_dbg_kv(0xc0,", ["\tpiano_dbg_ckpt(0x105);"])

_aft("flags.starting = 1;", ["\tpiano_dbg_ckpt(0x107);"])

_aft("result = OSRuntimeInitializeCPP(this);", ["\tpiano_dbg_ckpt(0x108);"])

_aft("result = startfunc(kmod_info, kmodStartData);", ["\tpiano_dbg_ckpt(0x10a);"])

_aft("piano_dbg_kv(0xc2,", ["\t\tpiano_dbg_ckpt(0x10b);"])





# ---- paclr36: value checkpoints + bounded segment walk ----------------------

sc = dst / "serial_console.c"

sct = sc.read_text()

ring_line = "volatile uint64_t piano_ckpt_ring[256] __attribute__((aligned(64)));"

assert sct.count(ring_line) == 1

sct = sct.replace(ring_line, ring_line + "\nvolatile uint64_t piano_ckptv_ring[256][2] __attribute__((aligned(64)));", 1)

flush8 = "\tpiano_dbg_dcflush((const volatile void *)p, 8);\n}\n"

assert sct.count(flush8) == 1

sct = sct.replace(flush8, flush8 + """

void

piano_dbg_ckptv(uint32_t id, uint64_t v)

{

\tuint64_t s = ++piano_ckpt_seq;

\tvolatile uint64_t *p = (volatile uint64_t *)&piano_ckptv_ring[s & 0xff][0];

\tp[0] = (s << 32) | (uint64_t)id;

\tp[1] = v;

\tpiano_dbg_dcflush((const volatile void *)p, 16);

}

""", 1)

clr = "\tpiano_dbg_dcflush(&piano_ckpt_ring[0], 2048);"

assert sct.count(clr) == 1

sct = sct.replace(clr, clr + "\n\tfor (int piano_cj = 0; piano_cj < 256; piano_cj++) {\n\t\tpiano_ckptv_ring[piano_cj][0] = 0;\n\t\tpiano_ckptv_ring[piano_cj][1] = 0;\n\t}\n\tpiano_dbg_dcflush(&piano_ckptv_ring[0][0], 4096);", 1)

sc.write_text(sct)



kc = dst / "OSKext.cpp"

kt = kc.read_text()

decl = "extern void piano_dbg_kv(unsigned int code, unsigned long long v);"

assert kt.count(decl) >= 1

kt = kt.replace(decl, decl + "\nextern void piano_dbg_ckpt(unsigned int id);\nextern void piano_dbg_ckptv(unsigned int id, unsigned long long v);", 1)

walk_old = "    for (s = firstsegfromheader(mh); s != NULL; s = nextsegfromheader(mh, s)) {\n"

ind = "    "

walk_new = (ind + "unsigned piano_sn = 0;\n"

            + ind + "for (s = firstsegfromheader(mh); s != NULL && piano_sn < 400u;\n"

            + ind + "     s = nextsegfromheader(mh, s), piano_sn++) {\n"

            + ind + "\tif (piano_sn == 0) {\n"

            + ind + "\t\tpiano_dbg_ckptv(0x210, ((uint64_t)(uint32_t)mh->magic << 32) | (uint32_t)mh->ncmds);\n"

            + ind + "\t\tpiano_dbg_ckptv(0x211, (uint64_t)(uint32_t)mh->sizeofcmds);\n"

            + ind + "\t}\n"

            + ind + "\tpiano_dbg_ckptv(0x212, (uint64_t)piano_sn);\n")

assert kt.count(walk_old) == 1, kt.count(walk_old)

kt = kt.replace(walk_old, walk_new, 1)

pre = "\tpiano_dbg_ckptv(0x201, (uint64_t)(uintptr_t)kmod_info->address);\n"

call = ("\tstartfunc = (kern_return_t (*)(kmod_info_t *, void *))piano_probe94_pick(\n"

        "\t    (kernel_mach_header_t *)kmod_info->address,\n"

        "\t    (uint64_t)(uintptr_t)kmod_info->start);\n")

assert kt.count(call) == 1, kt.count(call)

kt = kt.replace(call, pre + call + "\tpiano_dbg_ckptv(0x203, (uint64_t)(uintptr_t)startfunc);\n", 1)

kc.write_text(kt)





# ---- paclr37: validated, bounded load-command walk for probe94 --------------

kc = dst / "OSKext.cpp"

kt = kc.read_text()

head = "static boolean_t\npiano_probe94_inseg(kernel_mach_header_t *mh, uint64_t addr)\n{"

tail = "\n}\n\nstatic uint64_t\npiano_probe94_pick("

i0 = kt.find(head)

i1 = kt.find(tail, i0)

assert i0 > 0 and i1 > i0

body = """

    char *p, *end;

    uint32_t i, ncmds;



    if (mh == NULL || addr == 0) {

        return FALSE;

    }

    if ((uint32_t)mh->magic != 0xfeedfacfu) {

        piano_dbg_ckptv(0x220, (uint64_t)(uint32_t)mh->magic);

        return FALSE;

    }

    ncmds = (uint32_t)mh->ncmds;

    piano_dbg_ckptv(0x220, ncmds);

    piano_dbg_ckptv(0x221, (uint64_t)(uint32_t)mh->sizeofcmds);

    if (ncmds == 0 || ncmds > 64u) {

        return FALSE;

    }

    p = (char *)mh + sizeof(kernel_mach_header_t);

    end = p + (uint32_t)mh->sizeofcmds;

    for (i = 0; i < ncmds; i++) {

        struct load_command *lc = (struct load_command *)p;

        if (p + sizeof(*lc) > end) {

            piano_dbg_ckptv(0x222, i);

            return FALSE;

        }

        if (lc->cmdsize < sizeof(*lc) || p + lc->cmdsize > end) {

            piano_dbg_ckptv(0x223, ((uint64_t)i << 32) | (uint32_t)lc->cmdsize);

            return FALSE;

        }

        if (lc->cmd == LC_SEGMENT_64) {

            kernel_segment_command_t *s = (kernel_segment_command_t *)lc;

            if (lc->cmdsize < sizeof(*s)) {

                piano_dbg_ckptv(0x224, i);

                return FALSE;

            }

            if (addr >= (uint64_t)s->vmaddr &&

                addr < (uint64_t)s->vmaddr + (uint64_t)s->vmsize) {

                piano_dbg_ckptv(0x225, ((uint64_t)i << 32) | (uint32_t)s->cmdsize);

                return TRUE;

            }

        }

        p += lc->cmdsize;

    }

    piano_dbg_ckptv(0x226, ncmds);"""

kt = kt[:i0] + head + body + kt[i1:]

kc.write_text(kt)





# paclr38: locate the post-KEC startup extension barrier with an ordered ring.

bsrc = (root / "src/libsa/bootstrap.cpp").read_text()

def _c_before(text, anchor, code):

    assert text.count(anchor) == 1, (anchor, text.count(anchor))

    return text.replace(anchor, "\tpiano_dbg_ckpt(0x%03x);\n" % code + anchor, 1)

def _c_after(text, anchor, code):

    assert text.count(anchor) == 1, (anchor, text.count(anchor))

    return text.replace(anchor, anchor + "\n\tpiano_dbg_ckpt(0x%03x);\n" % code, 1)

bsrc = "extern \"C\" void piano_dbg_ckpt(unsigned int);\n" + bsrc

_a = "static void\nbootstrapRecordStartupExtensions(void)\n{\n"

assert bsrc.count(_a) == 1

bsrc = bsrc.replace(_a, _a + "\tpiano_dbg_ckpt(0x300);\n", 1)

_a = "void\nKLDBootstrap::readStartupExtensions(void)\n{\n"

assert bsrc.count(_a) == 1

bsrc = bsrc.replace(_a, _a + "\tpiano_dbg_ckpt(0x301);\n", 1)

bsrc = _c_before(bsrc, "\tloadKernelComponentKexts();\n", 0x302)

bsrc = _c_after(bsrc, "\tloadKernelExternalComponents();\n", 0x303)

bsrc = _c_after(bsrc, "\treadBuiltinPersonalities();\n", 0x304)

bsrc = _c_after(bsrc, "\tOSKext::sendAllKextPersonalitiesToCatalog(true);\n", 0x305)

_a = "KLDBootstrap::readBuiltinPersonalities(void)\n{\n"

assert bsrc.count(_a) == 1

bsrc = bsrc.replace(_a, _a + "\tpiano_dbg_ckpt(0x310);\n", 1)

bsrc = _c_after(bsrc, "\tinfosect   = getsectbyname(\"__BUILTIN\", \"__info\");\n", 0x311)

bsrc = _c_after(bsrc, "\t\tbuiltinExtensions = OSDynamicCast(OSArray, parsedXML.get());\n", 0x312)

bsrc = _c_before(bsrc, "\tfor (i = 0; i < count; i++) {\n", 0x313)

_a = "\tfor (i = 0; i < count; i++) {\n"

bsrc = bsrc.replace(_a, _a + "\t\tpiano_dbg_ckpt(0x314);\n", 1)

_a = "finish:\n\treturn;\n}\n\n#if PRAGMA_MARK"

assert bsrc.count(_a) == 1

bsrc = bsrc.replace(_a, "finish:\n\tpiano_dbg_ckpt(0x316);\n\treturn;\n}\n\n#if PRAGMA_MARK", 1)

(dst / "bootstrap.cpp").write_text(bsrc)





# paclr39c: locate the barrier inside source_corecrypto14_bootstrap.

psrc = (root / "src/osfmk/prng/prng_random.c").read_text()

_a = "void\nsource_corecrypto14_bootstrap(void)\n{\n"

assert psrc.count(_a) == 1, psrc.count(_a)

psrc = psrc.replace(_a, _a + "    extern void piano_dbg_kv(uint32_t, uint64_t);\n    extern void piano_dbg_ckptv(uint32_t, uint64_t);\n    piano_dbg_ckptv(0x330, 0x3300);\n", 1)

_b = "    info.address = (vm_address_t)&_mh_execute_header;\n"

assert psrc.count(_b) == 1

psrc = psrc.replace(_b, "    piano_dbg_ckptv(0x331, 0x33100000ull | (uint64_t)mode);\n" + _b, 1)

_c = "    source_corecrypto14_status = corecrypto_kext_start(&info, NULL);\n"

assert psrc.count(_c) == 1

psrc = psrc.replace(_c, "    piano_dbg_ckptv(0x332, 0x3320);\n" + _c +

                    "    piano_dbg_ckptv(0x333, (0x3330ull) | ((uint64_t)(uint32_t)source_corecrypto14_status << 32));\n", 1)

_d = "    if (source_corecrypto14_status != KERN_SUCCESS || g_crypto_funcs == NULL) {\n"

assert psrc.count(_d) == 1

psrc = psrc.replace(_d, "    piano_dbg_ckptv(0x334, (uint64_t)(uintptr_t)g_crypto_funcs);\n" + _d, 1)

_e = "    /* Exercise the new KPI suffix through the kernel's actual table layout. */\n"

assert psrc.count(_e) == 1

psrc = psrc.replace(_e, "    piano_dbg_ckptv(0x335, 0x3350);\n" + _e, 1)

_f = "    cc_clear(sizeof(digest), digest);\n"

assert psrc.count(_f) == 1

psrc = psrc.replace(_f, "    piano_dbg_ckptv(0x336, 0x3360);\n" + _f, 1)

g_a = "register_and_init_prng(struct cckprng_ctx *ctx, const struct cckprng_funcs *funcs)\n{\n"

assert psrc.count(g_a) == 1, psrc.count(g_a)

_head, _tail = psrc.split(g_a, 1)

_tail = "\textern void piano_dbg_ckptv(uint32_t, uint64_t);\n\tpiano_dbg_ckptv(0x350, 0x3500);\n" + _tail

def _pv(text, anchor, code, before=True):

    assert text.count(anchor) == 1, (anchor, text.count(anchor))

    s = "\tpiano_dbg_ckptv(0x%03x, 0x%04x);\n" % (code, code*0x100)

    return text.replace(anchor, (s+anchor) if before else (anchor+"\n"+s), 1)

_tail = _pv(_tail, "\tentropy_init(sizeof(entropyseed), entropyseed);", 0x351, False)

_iwg = "\tprng_funcs.init_with_getentropy(prng_ctx, MAX_CPUS, sizeof(kprngseed), kprngseed, sizeof(nonce), &nonce, entropy_provide, NULL);"

_tail = _pv(_tail, _iwg, 0x352, True)

_tail = _pv(_tail, _iwg, 0x353, False)

_tail = _pv(_tail, "\tprng_funcs.initgen(prng_ctx, boot_cpu_id);", 0x354, False)

_rs = "\tprng_funcs.reseed(prng_ctx, sizeof(kprng_reseed), kprng_reseed);"

_tail = _pv(_tail, _rs, 0x355, True)

_tail = _pv(_tail, _rs, 0x356, False)

_tail = _pv(_tail, "\tcc_clear(sizeof(entropyseed), entropyseed);", 0x357, True)

psrc = _head + g_a + _tail

(dst / "prng_random.c").write_text(psrc)



def _cv(text, anchor, code, after=True):

    assert text.count(anchor) == 1, (anchor, text.count(anchor))

    s = "\tpiano_dbg_ckptv(0x%03x, 0x%04x);\n" % (code, code * 0x100)

    return text.replace(anchor, (anchor + s) if after else (s + anchor), 1)



# paclr41: split entropy_init stages.

shutil.copy2(root / "src/osfmk/prng/entropy.c", dst / "entropy.c")

esrc = (dst / "entropy.c").read_text()

_a = "entropy_init(size_t seed_size, uint8_t *seed)\n{\n"

assert esrc.count(_a) == 1, esrc.count(_a)

esrc = esrc.replace(_a, _a + "\textern void piano_dbg_ckptv(uint32_t, uint64_t);\n\tpiano_dbg_ckptv(0x358, (uint64_t)seed_size);\n", 1)

_pair = "\tSHA512_Init(&entropy_data.sha512_ctx);\n\tSHA512_Update(&entropy_data.sha512_ctx, seed, seed_size);\n"

assert esrc.count(_pair) == 1

esrc = esrc.replace(_pair, "\tSHA512_Init(&entropy_data.sha512_ctx);\n\tpiano_dbg_ckptv(0x359, 0x35900);\n\tSHA512_Update(&entropy_data.sha512_ctx, seed, seed_size);\n\tpiano_dbg_ckptv(0x35a, 0x35a00);\n", 1)

esrc = _cv(esrc, "\tlck_mtx_init(&entropy_data.mutex, &entropy_data.lock_group, LCK_ATTR_NULL);\n", 0x35b)

(dst / "entropy.c").write_text(esrc)



# paclr41: record prng_ready and cpu numbers at register entry.

psrc2 = (dst / "prng_random.c").read_text()

_a = "\textern void piano_dbg_ckptv(uint32_t, uint64_t);\n"

assert psrc2.count(_a) == 1, psrc2.count(_a)

psrc2 = psrc2.replace(_a, _a + "\tpiano_dbg_ckptv(0x35c, (uint64_t)prng_ready);\n\tpiano_dbg_ckptv(0x35d, ((uint64_t)(uint32_t)cpu_number() << 32) | (uint32_t)boot_cpu_id);\n", 1)

psrc2 = psrc2.replace("\tpiano_dbg_ckptv(0x35d, ((uint64_t)(uint32_t)cpu_number() << 32) | (uint32_t)boot_cpu_id);\n",

    "\tpiano_dbg_ckptv(0x35d, ((uint64_t)(uint32_t)cpu_number() << 32) | (uint32_t)boot_cpu_id);\n"

    "\tpiano_dbg_ckptv(0x35e, (uint64_t)(uintptr_t)__builtin_return_address(0));\n"

    "\tpiano_dbg_ckptv(0x35f, (uint64_t)(uintptr_t)ctx);\n"

    "", 1)

(dst / "prng_random.c").write_text(psrc2)

psrc3 = (dst / "prng_random.c").read_text()

_a3 = "\tassert(!prng_ready);\n"

assert psrc3.count(_a3) == 1

psrc3 = psrc3.replace(_a3, "\t/* paclr43: corecrypto may replace an earlier registration */\n", 1)

_cv(psrc3, '    g_crypto_funcs->digest_fn(CRYPTO_DIGEST_ALG_SHA1, "abc", 3, digest, sizeof(sha1_abc));', 0x380, after=False)

psrc3 = psrc3.replace('    g_crypto_funcs->digest_fn(CRYPTO_DIGEST_ALG_SHA1, "abc", 3, digest, sizeof(sha1_abc));',

    '    g_crypto_funcs->digest_fn(CRYPTO_DIGEST_ALG_SHA1, "abc", 3, digest, sizeof(sha1_abc));\n    piano_dbg_ckptv(0x380, 0x38000);', 1)

psrc3 = psrc3.replace('    if (memcmp(digest, sha1_abc, sizeof(sha1_abc)) != 0) {',

    '    piano_dbg_ckptv(0x381, 0x38100);\n    if (memcmp(digest, sha1_abc, sizeof(sha1_abc)) != 0) {', 1)

psrc3 = psrc3.replace('    memset(key, 0x0b, sizeof(key));',

    '    piano_dbg_ckptv(0x382, 0x38200);\n    memset(key, 0x0b, sizeof(key));', 1)

psrc3 = psrc3.replace('    if (memcmp(digest, hmac_sha256, sizeof(digest)) != 0 ||',

    '    piano_dbg_ckptv(0x383, 0x38300);\n    if (memcmp(digest, hmac_sha256, sizeof(digest)) != 0 ||', 1)

psrc3 = psrc3.replace('    digest[0] ^= 1;',

    '    piano_dbg_ckptv(0x384, 0x38400);\n    digest[0] ^= 1;', 1)

psrc3 = psrc3.replace('    piano_dbg_ckptv(0x336, 0x3360);',

    '    piano_dbg_ckptv(0x385, 0x38500);\n    piano_dbg_ckptv(0x336, 0x3360);', 1)

assert psrc3.count('    g_crypto_funcs->digest_fn(CRYPTO_DIGEST_ALG_SHA1, "abc", 3, digest, sizeof(sha1_abc));') == 1

psrc3 = psrc3.replace('    g_crypto_funcs->digest_fn(CRYPTO_DIGEST_ALG_SHA1, "abc", 3, digest, sizeof(sha1_abc));',

    '    piano_dbg_ckptv(0x390, (uint64_t)(uintptr_t)g_crypto_funcs);\n'

    '    piano_dbg_ckptv(0x391, (uint64_t)(uintptr_t)g_crypto_funcs->digest_ctx_size_fn);\n'

    '    piano_dbg_ckptv(0x392, (uint64_t)(uintptr_t)g_crypto_funcs->digest_fn);\n'

    '    piano_dbg_ckptv(0x38a, (uint64_t)(uintptr_t)g_crypto_funcs->digest_fn);\n    g_crypto_funcs->digest_fn(CRYPTO_DIGEST_ALG_SHA1, "abc", 3, digest, sizeof(sha1_abc));', 1)

(dst / "prng_random.c").write_text(psrc3)





# ---- paclr53: publish both pthread registrations through kmem slots -------

shsrc = (root / "src/bsd/pthread/pthread_shims.c").read_text()

_anchor = ("void\n"

           "pthread_kext_register(pthread_functions_t fns, pthread_callbacks_t *callbacks)\n"

           "{\n")

assert shsrc.count(_anchor) == 1, shsrc.count(_anchor)

shsrc = shsrc.replace(_anchor, _anchor +

    "\tstruct piano_pt_call { uint64_t fns, cb, lr, se, sx; };\n"

    "\tstatic struct piano_pt_call piano_pt_calls[4];\n"

    "\tstatic unsigned piano_pt_n;\n"

    "\textern void piano_kmem_val(uint32_t, uint64_t);\n"

    "\tunsigned piano_pt_i = piano_pt_n++;\n"

    "\tif (piano_pt_i < 4) {\n"

    "\t\tpiano_pt_calls[piano_pt_i].fns = (uint64_t)(uintptr_t)fns;\n"

    "\t\tpiano_pt_calls[piano_pt_i].cb = (uint64_t)(uintptr_t)callbacks;\n"

    "\t\tpiano_pt_calls[piano_pt_i].lr = (uint64_t)(uintptr_t)__builtin_return_address(0);\n"

    "\t\tpiano_pt_calls[piano_pt_i].se = (uint64_t)(uintptr_t)pthread_functions;\n"

    "\t}\n"

    "\tpiano_kmem_val(0, (uint64_t)(uintptr_t)fns);\n"

    "\tpiano_kmem_val(1, (uint64_t)(uintptr_t)callbacks);\n"

    "\tpiano_kmem_val(2, (uint64_t)(uintptr_t)__builtin_return_address(0));\n"

    "\tpiano_kmem_val(3, (uint64_t)(uintptr_t)pthread_functions);\n"

    "\tpiano_kmem_val(4, (uint64_t)(uintptr_t)&pthread_functions);\n"

    "\tpiano_kmem_val(5, ((uint64_t)piano_pt_n << 32) | (piano_pt_i & 0xffffffffu));\n", 1)

_old = "\tif (pthread_functions != NULL) {\n\t\tpanic(\"Re-initialisation of pthread kext callbacks.\");\n\t}\n"

assert shsrc.count(_old) == 1, shsrc.count(_old)

shsrc = shsrc.replace(_old,

    "\tif (pthread_functions != NULL) {\n"

    "\t\tif (fns) {\n"

    "\t\t\tpthread_functions = fns;\n"

    "\t\t}\n"

    "\t}\n", 1)

_old = "\tif (fns) {\n\t\tpthread_functions = fns;\n\t}\n}"

assert shsrc.count(_old) == 1, shsrc.count(_old)

shsrc = shsrc.replace(_old,

    "\tif (fns) {\n"

    "\t\tpthread_functions = fns;\n"

    "\t}\n"

    "\tif (piano_pt_i < 4) {\n"

    "\t\tpiano_pt_calls[piano_pt_i].sx = (uint64_t)(uintptr_t)pthread_functions;\n"

    "\t\tpiano_kmem_val(6 + piano_pt_i, piano_pt_calls[piano_pt_i].sx);\n"

    "\t}\n"

    "\tif (piano_pt_i == 0) {\n"

    "\t\tuint64_t w0 = 0;\n"

    "\t\tif ((piano_pt_calls[0].fns >> 48) == 0xffff && (piano_pt_calls[0].fns & 7) == 0)\n"

    "\t\t\tw0 = *(volatile uint64_t *)(uintptr_t)piano_pt_calls[0].fns;\n"

    "\t\tpiano_kmem_val(10, w0);\n"

    "\t}\n"

    "}", 1)

(dst / "pthread_shims.c").write_text(shsrc)







# ---- paclr54: make bsd_init progress visible on the serial console --------

bsrc = (root / "src/bsd/kern/bsd_init.c").read_text()

_old = ("#if DEBUG_BSDINIT\n"

        "#define bsd_init_kprintf(x, ...) kprintf(\"bsd_init: \" x, ## __VA_ARGS__)\n"

        "#else\n"

        "#define bsd_init_kprintf(x, ...) boot_progress_stage(\"bsd_init: \" x)\n"

        "#endif\n")

assert bsrc.count(_old) == 1, bsrc.count(_old)

bsrc = bsrc.replace(_old, "#define bsd_init_kprintf(x, ...) kprintf(\"bsd_init: \" x, ## __VA_ARGS__)\n", 1)

_a = "\tbsd_init_kprintf(\"calling dlil_init\\n\");\n\tdlil_init();\n"

assert bsrc.count(_a) == 1

bsrc = bsrc.replace(_a, _a + "\tkprintf(\"bsd_init: dlil_init returned\\n\");\n", 1)

_a = "\tkern_return_t result = IOKitBSDInit();\n"

assert bsrc.count(_a) == 1

bsrc = bsrc.replace(_a, "\tkprintf(\"bsd_autoconf: calling IOKitBSDInit\\n\");\n\tkern_return_t result = IOKitBSDInit();\n\tkprintf(\"bsd_autoconf: IOKitBSDInit rc=%d\\n\", (int)result);\n", 1)

_a = "\tkprintf(\"bsd_autoconf: calling kminit\\n\");\n\tkminit();\n"

assert bsrc.count(_a) == 1

bsrc = bsrc.replace(_a, _a + "\tkprintf(\"bsd_autoconf: kminit done\\n\");\n", 1)

_a = "\tbsd_init_kprintf(\"vfs_mountroot\\n\");\n"

assert bsrc.count(_a) == 1

bsrc = bsrc.replace(_a, _a + "\tkprintf(\"bsd_init: entering vfs_mountroot\\n\");\n", 1)

(dst / "bsd_init.c").write_text(bsrc)





# ---- paclr56: skip the dlil embryonic handshake and log its count ---------

dsrc = (root / "src/bsd/net/dlil.c").read_text()

_old = ("\tlck_mtx_lock(&dlil_thread_sync_lock);\n"

        "\twhile (dlil_pending_thread_cnt != 0) {\n"

        "\t\tDLIL_PRINTF(\"%s: Waiting for all the create dlil kernel \"\n"

        "\t\t    \"threads to get scheduled at least once.\\n\", __func__);\n"

        "\t\t(void) msleep(&dlil_pending_thread_cnt, &dlil_thread_sync_lock,\n"

        "\t\t    (PZERO - 1), __func__, NULL);\n"

        "\t\tLCK_MTX_ASSERT(&dlil_thread_sync_lock, LCK_ASSERT_OWNED);\n"

        "\t}\n"

        "\tlck_mtx_unlock(&dlil_thread_sync_lock);\n")

assert dsrc.count(_old) == 1, dsrc.count(_old)

dsrc = dsrc.replace(_old,

    "\t/* paclr56: the bootstrap thread is not woken from this handshake on\n"

    "\t * this platform. A pending dlil worker is not a prerequisite for root\n"

    "\t * mount, so record the count and continue. */\n"

    "\tkprintf(\"PACLR64 dlil sync skipped cnt=%d\\n\", dlil_pending_thread_cnt);\n", 1)

(dst / "dlil.c").write_text(dsrc)

ssrc = (root / "src/bsd/net/dlil_subr.c").read_text()

_a = "dlil_decr_pending_thread_count(void)\n{\n"

assert ssrc.count(_a) == 1

ssrc = ssrc.replace(_a, _a + "\tkprintf(\"PACLR64 dlil_decr before cnt=%d\\n\", dlil_pending_thread_cnt);\n", 1)

(dst / "dlil_subr.c").write_text(ssrc)

isrc = (root / "src/bsd/net/dlil_input.c").read_text()

_a = "dlil_input_thread_cont(void *v, wait_result_t wres)\n{\n\tdlil_threading_info_ref_t inp = v;\n"

assert isrc.count(_a) == 1

isrc = isrc.replace(_a, _a + "\tkprintf(\"PACLR64 dlil_input_cont inp=%p wres=%d flags=%x\\n\", v, (int)wres, ((dlil_threading_info_ref_t)v)->dlth_flags);\n", 1)

(dst / "dlil_input.c").write_text(isrc)



for _f in ("bsd_init.c", "dlil.c", "dlil_subr.c", "dlil_input.c"):

    _p = dst / _f

    _t = _p.read_text()

    if _f == "bsd_init.c":

        _t = _t.replace("kprintf(", "printf(")

    else:

        _t = _t.replace('kprintf("PACLR64', 'printf("PACLR64')

    _p.write_text(_t)

print("bsd_init kprintf left:", (dst / "bsd_init.c").read_text().count("kprintf("))





# ---- paclr58: checkpoint skywalk_init --------------------------------------

sksrc = (root / "src/bsd/skywalk/core/skywalk.c").read_text()

def _ins(anchor, note):

    global sksrc

    assert sksrc.count(anchor) == 1, (note, sksrc.count(anchor))

    sksrc = sksrc.replace(anchor, anchor + "\tprintf(\"PACLR64 " + note + "\\n\");\n", 1)

_ins("\tsk_log_handle = os_log_create(\"com.apple.xnu\", \"skywalk\");\n", "oslog done")

_ins("\tskmem_init();\n", "skmem_init done")

_ins("\terror = nexus_init();\n", "nexus_init ret")

_ins("\t\terror = channel_init();\n", "channel_init ret")

_ins("\t\tnetns_init();\n", "netns done")

_ins("\t\tprotons_init();\n", "protons done")

_ins("\t\tflowidns_init();\n", "flowidns done")

_ins("\t\tskywalk_self_tests();\n", "self_tests done")

_ins("\t\tskmem_test_init();\n", "skmem_test done")

_ins("\t\tcht_test_init();\n", "cht_test done")

sksrc = sksrc.replace("error = nexus_init();\n\tprintf", "printf(\"PACLR64 nexus_init enter\\n\");\n\terror = nexus_init();\n\tprintf", 1)

sksrc = sksrc.replace("\tSK_LOCK();\n", "\tprintf(\"PACLR64 locks enter\\n\");\n\tSK_LOCK();\n", 1)

(dst / "skywalk.c").write_text(sksrc)





# ---- paclr59: checkpoint skmem_init ---------------------------------------

smsrc = (root / "src/bsd/skywalk/mem/skmem.c").read_text()

def _si(anchor, note):

    global smsrc

    assert smsrc.count(anchor) == 1, (note, smsrc.count(anchor))

    smsrc = smsrc.replace(anchor, anchor + "\tprintf(\"PACLR64 " + note + "\\n\");\n", 1)

_si("\t(void) skmem_cpu_cache_line_size();\n", "cacheline done")

_si("\tskmem_cache_pre_init();\n", "cache_pre_init done")

_si("\tskmem_region_init();\n", "region_init done")

_si("\tskmem_cache_init();\n", "cache_init done")

_si("\tpp_init();\n", "pp_init done")

_si("\tskmem_sys_region_init();\n", "sys_region done")

(dst / "skmem.c").write_text(smsrc)

_sw = (dst / "skywalk.c").read_text()

_a = "\tprintf(\"PACLR64 locks enter\\n\");\n\tSK_LOCK();\n"

assert _sw.count(_a) == 1

_sw = _sw.replace(_a, _a + "\tprintf(\"PACLR64 lock held\\n\");\n", 1)

(dst / "skywalk.c").write_text(_sw)





# ---- paclr60: checkpoints inside skmem_sys_region_init --------------------

sm2 = (dst / "skmem.c").read_text()

def _s2(anchor, note, after=True):

    global sm2

    assert sm2.count(anchor) == 1, (note, sm2.count(anchor))

    ins = "\tprintf(\"PACLR64 " + note + "\\n\");\n"

    sm2 = sm2.replace(anchor, (anchor + ins) if after else (ins + anchor), 1)

_s2("\tskmem_region_params_config(&srp);\n", "params config done")

_s2("\tsk_sys_region = skmem_region_create(\"global\", &srp, NULL, NULL, NULL);\n", "region create ret", after=True)

_s2("\tsk_sys_region = skmem_region_create(\"global\", &srp, NULL, NULL, NULL);\n", "region create enter", after=False)

_s2("\tsk_sys_obj = skmem_region_alloc(sk_sys_region, &maddr, NULL,\n", "region alloc enter", after=False)

_s2("\tsk_sys_objsize = SK_SYS_OBJSIZE_DEFAULT;\n", "region alloc ret")

_s2("\tskmem_sysctl_init();\n", "sysctl init ret")

(dst / "skmem.c").write_text(sm2)





# ---- paclr61: defer the skmem sysctl mirror copy --------------------------

sm3 = (dst / "skmem.c").read_text()

_a = "\tskmem_sysctl_init();\n"

assert sm3.count(_a) == 1, sm3.count(_a)

sm3 = sm3.replace(_a, "\tprintf(\"PACLR64 skmem_sysctl_init deferred\\n\");\n", 1)

(dst / "skmem.c").write_text(sm3)

_b = (dst / "bsd_init.c").read_text()

_a = "\t(void) skywalk_init();\n"

assert _b.count(_a) == 1

_b = _b.replace(_a, _a + "\tprintf(\"bsd_init: skywalk_init returned\\n\");\n", 1)

(dst / "bsd_init.c").write_text(_b)



shutil.copy2(root / "src/iokit/bsddev/IOKitBSDInit.cpp", dst / "IOKitBSDInit.cpp")



# ---- paclr69: IOKit config-path probes around IOResources ----

# ---- paclr70: delay_for_interval spins on the timebase when callouts are dead ----

shutil.copy2(root / "src/osfmk/kern/clock.c", dst / "clock.c")

cp = (dst / "clock.c").read_text()

_a = """	clock_interval_to_absolutetime_interval(interval, scale_factor, &abstime);



	_clock_delay_until_deadline(abstime, mach_absolute_time() + abstime);

"""

assert cp.count(_a) == 1

_b = """	clock_interval_to_absolutetime_interval(interval, scale_factor, &abstime);



	{

		uint64_t piano_deadline = mach_absolute_time() + abstime;

		while (mach_absolute_time() < piano_deadline) {

		}

	}

"""

cp = cp.replace(_a, _b, 1)

_c = """	clock_interval_to_absolutetime_interval(interval, scale_factor, &abstime_interval);

	clock_interval_to_absolutetime_interval(leeway, scale_factor, &abstime_leeway);



	_clock_delay_until_deadline_with_leeway(abstime_interval, mach_absolute_time() + abstime_interval, abstime_leeway);

"""

assert cp.count(_c) == 1

_d = """	clock_interval_to_absolutetime_interval(interval, scale_factor, &abstime_interval);

	clock_interval_to_absolutetime_interval(leeway, scale_factor, &abstime_leeway);



	{

		uint64_t piano_deadline = mach_absolute_time() + abstime_interval;

		while (mach_absolute_time() < piano_deadline) {

		}

	}

"""

cp = cp.replace(_c, _d, 1)

(dst / "clock.c").write_text(cp)

print("paclr70 spin patch", len(cp))

# ---- paclr81: park the first virtual-timer deadline before PPI27 is enabled ----

shutil.copy2(root / "src/osfmk/arm/arm_init.c", dst / "arm_init.c")

ap = (dst / "arm_init.c").read_text()

_gic = r"""

/* piano (SM8750): GICv3 bring-up for the architected timer (paclr81).

 *

 * XNU's arm64 stubs are complete (sleh_fiq -> rtclock_intr, sleh_irq ->

 * cdp->interrupt_handler). Nothing on this platform programs the GIC, so

 * fiq_context_init() enabled CNTV_CTL_EL0 with no route for PPI 27.

 *

 * SM8750 values from the device tree: GICD 0x16000000, GICR 0x16080000,

 * redistributor stride 0x40000. GICD_CTLR reads 0xd0 (ARE_NS|DS and one

 * more bit), so this GIC has a single security state: group 0 does not

 * exist, group 1 is enabled through bit 0 of GICD_CTLR and the timer

 * arrives as IRQ. A small handler drains ICC_IAR1_EL1 and calls

 * rtclock_intr(FALSE). For a DS=0 GIC the timer goes to group 0 and uses

 * the existing FIQ path. piano-gic=0 disables; piano-gic-irq=0/1 forces

 * the delivery mode.

 */

#define PIANO_GICD_PHYS   0x16000000ULL

#define PIANO_GICR_PHYS   0x16080000ULL

#define PIANO_GICR_STRIDE 0x40000ULL

#define PIANO_GICR_FRAMES 8

#define PIANO_GICD_CTLR        0x0000u

#define PIANO_GICD_ENGRP       ((1u << 0) | (1u << 1))

#define PIANO_GICD_ARE_NS      (1u << 4)

#define PIANO_GICD_DS          (1u << 6)

#define PIANO_GICR_TYPER       0x0008u

#define PIANO_GICR_WAKER       0x0014u

#define PIANO_GICR_SGI         0x10000u

#define PIANO_GICR_IGROUPR0    (PIANO_GICR_SGI + 0x0080u)

#define PIANO_GICR_ISENABLER0  (PIANO_GICR_SGI + 0x0100u)

#define PIANO_GICR_ISPENDR0    (PIANO_GICR_SGI + 0x0200u)

#define PIANO_GICR_IPRIORITYR  (PIANO_GICR_SGI + 0x0400u)

#define PIANO_GICR_ICFGR1      (PIANO_GICR_SGI + 0x0C04u)

#define PIANO_TIMER_INTID      27u



uint64_t piano_gic_irqs;

static volatile uint8_t *piano_gic_rd;

volatile uint8_t *piano_gic_all_rd;



static void

piano_gic_irq_handler(void *target __unused, void *refCon __unused,

    void *nub __unused, int source __unused)

{

	uint64_t iar = __builtin_arm_rsr64("S3_0_C12_C12_0"); /* ICC_IAR1_EL1 */

	uint32_t id = (uint32_t)(iar & 0xffffffu);



	if (id == PIANO_TIMER_INTID) {

		piano_gic_irqs++;

		if (piano_gic_irqs < 8) {

			printf("pg: timer irq %llu ctl %llx\n", piano_gic_irqs,

			    __builtin_arm_rsr64("CNTV_CTL_EL0"));

		}

		/* The deadline can be EndOfAllTime while CVAL stays in the past,

		 * so the level line would re-assert forever. Mask it; rtclock_intr

		 * unmasks again when it arms the next deadline.

		 */

		__builtin_arm_wsr64("CNTV_CTL_EL0", 2);

		__builtin_arm_isb(ISB_SY);

		rtclock_intr(FALSE);

	} else if (id < 1020u) {

		printf("pg: irq id %u\n", id);

	}

	if (id < 1020u) {

		__builtin_arm_wsr64("S3_0_C12_C12_1", iar); /* ICC_EOIR1_EL1 */

		__builtin_arm_isb(ISB_SY);

	}

}



void

piano_gicv3_init(void)

{

	static volatile uint8_t *gicd;

	static volatile uint8_t *gicr;

	static int cfg = -1;

	static int dist_done;

	uint64_t mpidr, sre, icc_ctlr, aff, typer = 0;

	uint32_t typer_lo, typer_hi, waker, waker0 = 0, ctlr, i, frames = PIANO_GICR_FRAMES;

	uint32_t frame = PIANO_GICR_FRAMES;

	/* GICR_*0 registers cover INTIDs 0..31, so the bit index is the INTID

	 * itself (PPI 27 is 0x08000000, not 1 << 11).

	 */

	uint32_t bit = 1u << PIANO_TIMER_INTID;

	int force = -1, ds, irq_mode;

	volatile uint8_t *rd;



	if (cfg < 0) {

		cfg = 1;

		PE_parse_boot_argn("piano-gic", &cfg, sizeof(cfg));

	}

	if (!cfg) {

		return;

	}

	if (gicd == NULL) {

		gicd = (volatile uint8_t *)ml_io_map(PIANO_GICD_PHYS, 0x10000);

	}

	if (gicr == NULL) {

		gicr = (volatile uint8_t *)ml_io_map(PIANO_GICR_PHYS, 0x200000);

	}

	piano_gic_all_rd = gicr;

	if (gicd == NULL || gicr == NULL) {

		printf("pg: map failed %p %p\n", gicd, gicr);

		return;

	}



	sre = __builtin_arm_rsr64("S3_0_C12_C12_5");     /* ICC_SRE_EL1 */

	if ((sre & 1) == 0) {

		__builtin_arm_wsr64("S3_0_C12_C12_5", sre | 1);

		__builtin_arm_isb(ISB_SY);

		sre = __builtin_arm_rsr64("S3_0_C12_C12_5");

	}

	icc_ctlr = __builtin_arm_rsr64("S3_0_C12_C12_4"); /* ICC_CTLR_EL1 */

	ctlr = *(volatile uint32_t *)(gicd + PIANO_GICD_CTLR);

	mpidr = __builtin_arm_rsr64("MPIDR_EL1");

	ds = ((icc_ctlr & 1) != 0) || ((ctlr & PIANO_GICD_DS) != 0);

	irq_mode = ds;

	PE_parse_boot_argn("piano-gic-irq", &force, sizeof(force));

	if (force >= 0) {

		irq_mode = force != 0;

	}



	for (i = 0; i < frames; i++) {

		volatile uint8_t *f = gicr + (uint64_t)i * PIANO_GICR_STRIDE;

		typer_lo = *(volatile uint32_t *)(f + PIANO_GICR_TYPER);

		typer_hi = *(volatile uint32_t *)(f + PIANO_GICR_TYPER + 4);

		aff = ((uint64_t)typer_hi << 32) | typer_lo;

		if ((aff >> 32) == (mpidr & 0x00ffffffULL) &&

		    ((aff >> 56) & 0xff) == ((mpidr >> 32) & 0xff)) {

			frame = i;

			typer = aff;

			break;

		}

		if (typer_lo & (1u << 4)) {	/* GICR_TYPER.Last */

			break;

		}

	}



	printf("pg: ctlr %x ds %d mode %s fr %u mpidr %llx\n", ctlr, ds,

	    irq_mode ? "irq" : "fiq", frame, mpidr);

	if (frame == PIANO_GICR_FRAMES) {

		printf("pg: no redistributor\n");

		return;

	}

	rd = gicr + (uint64_t)frame * PIANO_GICR_STRIDE;

	piano_gic_rd = rd;



	if (!dist_done) {

		uint32_t want = ctlr | PIANO_GICD_ARE_NS | PIANO_GICD_ENGRP;

		*(volatile uint32_t *)(gicd + PIANO_GICD_CTLR) = want;

		__builtin_arm_isb(ISB_SY);

		dist_done = 1;

		printf("pg: dist %x -> %x\n", ctlr,

		    *(volatile uint32_t *)(gicd + PIANO_GICD_CTLR));

	}



	/* This GIC (GIC-700 class) uses bit1 = ProcessorSleep and bit2 =

	 * ChildrenAsleep, measured as 0x6 while asleep (ArmCpu.cpp agrees).

	 */

	waker = *(volatile uint32_t *)(rd + PIANO_GICR_WAKER);

	waker0 = waker;

	*(volatile uint32_t *)(rd + PIANO_GICR_WAKER) = waker & ~2u;

	__builtin_arm_dmb(0xb);	/* DMB ISH */

	{

		uint64_t w0 = __builtin_arm_rsr64("CNTVCT_EL0"), w1 = w0;

		for (i = 0; i < 4000000u; i++) {

			if ((*(volatile uint32_t *)(rd + PIANO_GICR_WAKER) & 4u) == 0) {

				break;

			}

			w1 = __builtin_arm_rsr64("CNTVCT_EL0");

			if (w1 - w0 > 400000ull) {	/* ~20 ms at 19.2 MHz */

				break;

			}

		}

	}

	waker = *(volatile uint32_t *)(rd + PIANO_GICR_WAKER);



	if (irq_mode) {

		*(volatile uint32_t *)(rd + PIANO_GICR_IGROUPR0) |=

		    *(volatile uint32_t *)(rd + PIANO_GICR_IGROUPR0) | bit;

	} else {

		*(volatile uint32_t *)(rd + PIANO_GICR_IGROUPR0) &=

		    ~bit;

	}

	*(volatile uint32_t *)(rd + PIANO_GICR_ICFGR1) &=

	    ~(3u << ((PIANO_TIMER_INTID - 16u) * 2u));

	*(volatile uint8_t *)(rd + PIANO_GICR_IPRIORITYR + PIANO_TIMER_INTID) = 0xa0;

	*(volatile uint32_t *)(rd + PIANO_GICR_ISENABLER0) = bit;



	__builtin_arm_wsr64("S3_0_C4_C6_0", 0xff);       /* ICC_PMR_EL1 */

	__builtin_arm_wsr64("S3_0_C12_C12_4", 0);        /* ICC_CTLR_EL1: EOImode 0 */

	if (irq_mode) {

		__builtin_arm_wsr64("S3_0_C12_C12_3", 0); /* ICC_BPR1_EL1 */

		ml_install_interrupt_handler(NULL, 0, NULL,

		    (IOInterruptHandler)piano_gic_irq_handler, NULL);

		__builtin_arm_wsr64("S3_0_C12_C12_7", 1); /* ICC_IGRPEN1_EL1 */

	} else {

		__builtin_arm_wsr64("S3_0_C12_C8_3", 0);  /* ICC_BPR0_EL1 */

		__builtin_arm_wsr64("S3_0_C12_C12_6", 1); /* ICC_IGRPEN0_EL1 */

	}

	__builtin_arm_isb(ISB_SY);



	printf("pg: wake %x typer %llx grp %x en %x pnd %x\n", waker0, typer,

	    *(volatile uint32_t *)(rd + PIANO_GICR_IGROUPR0),

	    *(volatile uint32_t *)(rd + PIANO_GICR_ISENABLER0),

	    *(volatile uint32_t *)(rd + PIANO_GICR_ISPENDR0));

	{

		uint64_t c0 = __builtin_arm_rsr64("CNTV_CTL_EL0");

		uint64_t tv = __builtin_arm_rsr64("CNTV_TVAL_EL0");

		uint64_t v0 = __builtin_arm_rsr64("CNTVCT_EL0"), v1 = v0;

		uint32_t p0 = *(volatile uint32_t *)(rd + PIANO_GICR_ISPENDR0);

		uint64_t n;

		for (n = 0; n < 4000000ull; n++) {

			v1 = __builtin_arm_rsr64("CNTVCT_EL0");

			if (v1 - v0 > 200000ull) {

				break;

			}

		}

		printf("pg: t ctl %llx tval %llx dc %llu pnd %x->%x\n", c0, tv,

		    v1 - v0, p0, *(volatile uint32_t *)(rd + PIANO_GICR_ISPENDR0));

		printf("pg: t2 ctl %llx pnd %x\n",

		    __builtin_arm_rsr64("CNTV_CTL_EL0"),

		    *(volatile uint32_t *)(rd + PIANO_GICR_ISPENDR0));

	}

	printf("pg: hppir %llx igrpen0 %llx igrpen1 %llx sre %llx\n",

	    __builtin_arm_rsr64("S3_0_C12_C12_2"),

	    __builtin_arm_rsr64("S3_0_C12_C12_6"),

	    __builtin_arm_rsr64("S3_0_C12_C12_7"),

	    __builtin_arm_rsr64("S3_0_C12_C12_5"));

	/* fiq_context_init(TRUE) runs immediately after this and only sets

	 * ENABLE. CNTV_TVAL resets to an unknown value, usually 0, which makes

	 * CVAL already past and PPI 27 level-assert forever before the vector

	 * table and rtclock are ready. Park the first deadline ~112 s out;

	 * rtclock_init() -> setPop() overwrites TVAL with the real deadline.

	 */

	__builtin_arm_wsr64("CNTV_TVAL_EL0", 0x7fffffffu);

	__builtin_arm_isb(ISB_SY);

	printf("pg: armed tv %llx cval %llx ctl %llx\n",

	    __builtin_arm_rsr64("CNTV_TVAL_EL0"),

	    __builtin_arm_rsr64("CNTV_CVAL_EL0"),

	    __builtin_arm_rsr64("CNTV_CTL_EL0"));

}

/* Runs after fiq_context_init(TRUE) enabled CNTV_CTL_EL0: is PPI 27 pending,

 * and does the CPU interface see it?

 */

#define PIANO_GICR_ICENABLER0 (PIANO_GICR_SGI + 0x0180u)

void

piano_gicv3_mask_timer(void)

{

	volatile uint8_t *rd = piano_gic_rd;

	uint32_t bit = 1u << PIANO_TIMER_INTID;

	uint32_t e0, p0, e1, p1;

	if (rd == NULL) { printf("pgm: no rd\n"); return; }

	e0 = *(volatile uint32_t *)(rd + PIANO_GICR_ISENABLER0);

	p0 = *(volatile uint32_t *)(rd + PIANO_GICR_ISPENDR0);

	*(volatile uint32_t *)(rd + PIANO_GICR_ICENABLER0) = bit;

	__builtin_arm_dmb(0xb);

	*(volatile uint32_t *)(rd + PIANO_GICR_ISPENDR0) = bit;

	__builtin_arm_dmb(0xb);

	__builtin_arm_isb(ISB_SY);

	e1 = *(volatile uint32_t *)(rd + PIANO_GICR_ISENABLER0);

	p1 = *(volatile uint32_t *)(rd + PIANO_GICR_ISPENDR0);

	printf("pgm: en %x->%x pnd %x->%x hp %llx\n", e0, e1, p0, p1,

	    __builtin_arm_rsr64("S3_0_C12_C12_2"));

}



void

piano_gicv3_probe(void)

{

	volatile uint8_t *rd = piano_gic_rd;

	uint64_t ctl, hppir, sre, v0, v1 = 0;

	uint32_t p0, p1, w0, w1, i;



	if (rd == NULL) {

		printf("pgp: no redistributor\n");

		return;

	}

	ctl = __builtin_arm_rsr64("CNTV_CTL_EL0");

	/* Read-only probe: piano_gicv3_init() parked the first deadline far

	 * enough out that nothing asserts while interrupts are still masked.

	 */

	w0 = *(volatile uint32_t *)(rd + PIANO_GICR_WAKER);

	p0 = *(volatile uint32_t *)(rd + PIANO_GICR_ISPENDR0);

	__builtin_arm_wsr64("S3_0_C4_C6_0", 0xff);	/* ICC_PMR_EL1 */

	__builtin_arm_isb(ISB_SY);

	v0 = __builtin_arm_rsr64("CNTVCT_EL0");

	for (i = 0; i < 4000000u; i++) {

		v1 = __builtin_arm_rsr64("CNTVCT_EL0");

		if (v1 - v0 > 200000ull) {	/* ~10 ms */

			break;

		}

	}

	p1 = *(volatile uint32_t *)(rd + PIANO_GICR_ISPENDR0);

	w1 = *(volatile uint32_t *)(rd + PIANO_GICR_WAKER);

	hppir = __builtin_arm_rsr64("S3_0_C12_C12_2");	/* ICC_HPPIR1_EL1 */

	sre = __builtin_arm_rsr64("S3_0_C12_C12_5");

	printf("pgp: ctl %llx w %x->%x pnd %x->%x hp %llx sre %llx irq %llu\n",

	    ctl, w0, w1, p0, p1, hppir, sre, piano_gic_irqs);

	printf("pgp: ctl2 %llx cval %llx irq %llu\n",

	    __builtin_arm_rsr64("CNTV_CTL_EL0"),

	    __builtin_arm_rsr64("CNTV_CVAL_EL0"), piano_gic_irqs);

}"""

ap = ap.replace("collection_base_pointers);", "collection_base_pointers, 0, 0);")

_a = "#include <pexpert/pexpert.h>\n"

assert ap.count(_a) == 1

ap = ap.replace(_a, _a + _gic, 1)

_b = "\tfiq_context_init(TRUE);\n"

assert ap.count(_b) == 2

ap = ap.replace(_b, "\tpiano_gicv3_init();\n" + _b + "\tpiano_gicv3_probe();\n")

(dst / "arm_init.c").write_text(ap)

print("paclr81 gic patch", len(ap))

shutil.copy2(root / "src/iokit/Kernel/IOService.cpp", dst / "IOService.cpp")

ip = (dst / "IOService.cpp").read_text()

e = "void\nIOService::doServiceMatch( IOOptionBits options )\n{\n"

assert ip.count(e) == 1

ip = ip.replace(e, e + '\tif (this == gIOResources) IOLog("piano:cfg enter\\n");\n', 1)

f = "\t\tmatches = gIOCatalogue->findDrivers( this, &catalogGeneration );\n"

assert ip.count(f) == 1

ip = ip.replace(f, f + '\t\tif (this == gIOResources) IOLog("piano:cfg findDrivers %p\\n", matches);\n', 1)

g = "\t\t\tinvokeNotifiers(&notifiers[0]);\n\t\t\tif (keepGuessing && matches->getCount() && (kIOReturnSuccess == getResources())) {\n"

assert ip.count(g) == 1

ip = ip.replace(g, "\t\t\tinvokeNotifiers(&notifiers[0]);\n\t\t\tif (this == gIOResources) IOLog(\"piano:cfg notifiers done\\n\");\n\t\t\tif (keepGuessing && matches->getCount() && (kIOReturnSuccess == getResources())) {\n", 1)

h2 = "\t\t\t\tprobeCandidates( matches );\n"

assert ip.count(h2) == 1

ip = ip.replace(h2, '\t\t\t\tif (this == gIOResources) IOLog("piano:cfg probe begin %u\\n", (unsigned)matches->getCount());\n\t\t\t\tprobeCandidates( matches );\n\t\t\t\tif (this == gIOResources) IOLog("piano:cfg probe end\\n");\n', 1)

i2 = "\t__state[1] &= ~kIOServiceConfigRunning;\n"

assert ip.count(i2) == 1

ip = ip.replace(i2, '\tif (this == gIOResources) IOLog("piano:cfg leave\\n");\n' + i2, 1)

j2 = "\t\t\t\tnewInst = inst->probe( this, &score );\n"

assert ip.count(j2) == 1

ip = ip.replace(j2, '\t\t\t\tif (this == gIOResources) IOLog("piano:cfg probe %s (%s)\\n", inst->getMetaClass()->getClassName(), getName());\n' + j2 + '\t\t\t\tif (this == gIOResources) IOLog("piano:cfg probe rc %p\\n", newInst);\n', 1)

k2 = "\t\t\t\t\t\tstarted = startCandidate( inst );\n"

assert ip.count(k2) == 1

ip = ip.replace(k2, '\t\t\t\t\t\tif (this == gIOResources) IOLog("piano:cfg start %s (%s)\\n", inst->getMetaClass()->getClassName(), getName());\n' + k2 + '\t\t\t\t\t\tif (this == gIOResources) IOLog("piano:cfg start rc %d\\n", started);\n', 1)

(dst / "IOService.cpp").write_text(ip)

print("paclr69 iokit probe patch", len(ip))





# ---- paclr68: walk IORegistry instead of the blocking match iterator ----

ib = (dst / "IOKitBSDInit.cpp").read_text()

ib = ib.replace('\tint                 wdt = 0;\n', '\tint                 wdt = 0;\n\tunsigned int        polls = 0;\n', 1)

_start = ib.index('\tIOLog("piano: IOBSD resource=')

_end = ib.index('\tmatching->release();\n\tmatching = NULL;', _start)

ib = (ib[:_start] +

      '\tIOLog("piano: IOBSD resource wait bypassed; walking media registry\\n");\n'

      '\tservice = NULL;\n' +

      ib[_end:])



_helper = r'''

static void

pianoRegistryWalk(IORegistryEntry *entry, unsigned depth, int *visited, int *emitted)

{

	if (!entry || depth > 18 || *emitted >= 96) return;

	++*visited;

	const char *cls = entry->getMetaClass()->getClassName();

	OSString *uuid = OSDynamicCast(OSString, entry->getProperty("UUID"));

	OSString *content = OSDynamicCast(OSString, entry->getProperty("Content"));

	OSString *bsd = OSDynamicCast(OSString, entry->getProperty("BSD Name"));

	OSBoolean *whole = OSDynamicCast(OSBoolean, entry->getProperty("Whole"));

	OSNumber *size = OSDynamicCast(OSNumber, entry->getProperty("Size"));

	bool interesting = depth <= 2 || uuid || content || bsd ||

	    !strcmp(cls, "IOMedia") || !strcmp(cls, "IOBlockStorageDriver") ||

	    !strcmp(cls, "NativeUfs") || !strcmp(cls, "NativeUfsBlock") ||

	    !strcmp(cls, "AppleAPFSContainer") || !strcmp(cls, "AppleAPFSVolume");

	if (interesting) {

		IOService *srv = OSDynamicCast(IOService, entry);

		IOLog("piano: reg d=%u class=%s uuid=%s content=%s bsd=%s whole=%d size=%llu busy=%u matched=%u\n",

		    depth, cls ? cls : "?", uuid ? uuid->getCStringNoCopy() : "-",

		    content ? content->getCStringNoCopy() : "-", bsd ? bsd->getCStringNoCopy() : "-",

		    whole ? (int)whole->getValue() : -1,

		    size ? (unsigned long long)size->unsigned64BitValue() : 0ULL,

		    srv ? srv->getBusyState() : 0,

		    srv ? ((srv->getState() & kIOServiceMatchedState) ? 1u : 0u) : 0u);

		++*emitted;

	}

	OSIterator *kids = entry->getChildIterator(gIOServicePlane);

	if (kids) {

		IORegistryEntry *child = NULL;

		while (*emitted < 96 && (child = OSDynamicCast(IORegistryEntry, kids->getNextObject()))) {

			pianoRegistryWalk(child, depth + 1, visited, emitted);

		}

		kids->release();

	}

}

'''

_anchor = 'kern_return_t\nIOFindBSDRoot('

assert ib.count(_anchor) == 1

ib = ib.replace(_anchor, "#include <string.h>\n" + _helper + '\n' + _anchor, 1)



_loop_start = ib.index('\tPE_parse_boot_argn("wdt", &wdt, sizeof(wdt));\n')

_loop_end = ib.index('\t} while (!service);\n', _loop_start) + len('\t} while (!service);\n')

_newloop = r'''	PE_parse_boot_argn("wdt", &wdt, sizeof(wdt));

	IOLog("piano: media walk begin\n");

	IOSleep(3000);

	{

		int register_visited = 0, register_emitted = 0;

		pianoRegistryWalk(IORegistryEntry::getRegistryRoot(), 0,

		    &register_visited, &register_emitted);

		IOLog("piano: media walk end visited=%d emitted=%d\n", register_visited, register_emitted);

	}

	IOLog("piano: media wait bounded match 30s\n");

	matching->retain();

	service = IOService::waitForMatchingService(matching, 30ULL * kSecondScale);

	IOLog("piano: media wait returned service=%p\n", service);

'''

ib = ib[:_loop_start] + _newloop + ib[_loop_end:]

(dst / "IOKitBSDInit.cpp").write_text(ib)

print("paclr68 registry walk patch", len(ib))





# ---- ufs90: printf milestones + bootstrap-thread stage probes (no per-entry SUBC/RETC) ----

ss = (dst / "startup.c").read_text()

def _mark(anchor, tag, before=False):

    global ss

    assert ss.count(anchor) == 1, (tag, ss.count(anchor))

    line = '\tprintf("pgm: %s\\n");\n' % tag

    ss = ss.replace(anchor, (line + anchor) if before else (anchor + line), 1)

ss = ss.replace("\t(void) spllo();         /* Allow interruptions */\n", "\textern void piano_pstore_raw(const char *, int);\n\textern void piano_pstore_hex(const char *, unsigned long long);\n\tunsigned long long _h;\n\tpiano_pstore_raw(\"R:preS\\n\", 7);\n\t__asm__ volatile(\"mrs %0, icc_hppir1_el1\" : \"=r\"(_h)); piano_pstore_hex(\"HPPIR1\", _h);\n\t__asm__ volatile(\"mrs %0, icc_pmr_el1\" : \"=r\"(_h)); piano_pstore_hex(\"PMR\", _h);\n\t__asm__ volatile(\"mrs %0, icc_igrpen1_el1\" : \"=r\"(_h)); piano_pstore_hex(\"IGRPEN1\", _h);\n\t__asm__ volatile(\"mrs %0, daif\" : \"=r\"(_h)); piano_pstore_hex(\"DAIF\", _h);\n\t__asm__ volatile(\"mrs %0, cntv_ctl_el0\" : \"=r\"(_h)); piano_pstore_hex(\"CNTVCTL\", _h);\n\t_h |= 2; __asm__ volatile(\"msr cntv_ctl_el0, %0\" :: \"r\"(_h));\n\t__asm__ volatile(\"mrs %0, icc_hppir1_el1\" : \"=r\"(_h)); piano_pstore_hex(\"HPPIR1b\", _h);\n\t(void) spllo();\n\tpiano_pstore_raw(\"R:postS\\n\", 8);\n", 1)

_sc = (dst / "serial_console.c").read_text()

_anchor = "void console_pstore_init(void);\n"

assert _sc.count(_anchor) == 1

_sc = _sc.replace(_anchor, "void piano_pstore_raw(const char *s, int n) { console_pstore_put(s, n); }\nvoid piano_pstore_hex(const char *tag, unsigned long long v) { char b[48]; int n = 0; while (*tag) { b[n++] = *tag++; } b[n++] = 0x3a; for (int i = 60; i >= 0; i -= 4) { int d = (int)((v >> i) & 0xf); b[n++] = (char)(d < 10 ? 0x30 + d : 0x61 + d - 10); } b[n++] = 0x0a; console_pstore_put(b, n); }\n" + _anchor, 1)

(dst / "serial_console.c").write_text(_sc)

_mark("\tinitialize_screen(NULL, kPEAcquireScreen);\n", "initialize_screen", before=True)

_mark("\tpiano_dbg_kv(0x4a, 0x4a00);   /* probe43: initialize_screen returned */\n", "initialize_screen done")

_mark("\tvm_commpage_text_init();\n", "commpage done")

_mark("\tmac_policy_initmach();\n", "mac_policy done")

_mark("\ttrust_cache_runtime_init();\n", "trust_cache_runtime done")

_mark("\tload_static_trust_cache();\n", "trust_cache loaded")

_mark("\tOSKextRemoveKextBootstrap();\n", "kext bootstrap removed")

_mark("\tmachine_lockdown();\n", "machine_lockdown done")

_mark("\tPE_lockdown_iokit();\n", "PE_lockdown_iokit done")

_mark("\tbsd_init();\n", "entering bsd_init", before=True)



def _surround(anchor, tag):

    global ss

    assert ss.count(anchor) == 1, (tag, ss.count(anchor))

    ss = ss.replace(anchor, '\tprintf("tB %s in\\n");\n' % tag + anchor + '\tprintf("tB %s out\\n");\n' % tag, 1)



for _sub in ("THREAD_CALL", "SYSCTL", "EARLY_BOOT", "LOCKDOWN"):

    _surround("\tkernel_startup_initialize_upto(STARTUP_SUB_%s);\n" % _sub, _sub)



def _log2printf(tag):

    global ss

    old = 'kernel_bootstrap_thread_log("%s");' % tag

    assert ss.count(old) == 1, (tag, ss.count(old))

    ss = ss.replace(old, 'printf("tB %s\\n");' % tag, 1)



for _tag in ("idle_thread_create", "sched_startup", "thread_daemon_init", "thread_bind",

             "mapping_adjust", "clock_service_create"):

    _log2printf(_tag)

_surround("\tPE_init_iokit();\n", "PE_init_iokit")

_mark("\tdevice_service_create();\n", "device_service_create", before=True)

_mark("\tphys_carveout_init();\n", "phys_carveout_init", before=True)

_mark("\tpiano_dbg_kv(0x48, 0x4800);   /* probe43: kernel_bootstrap_thread entry */\n", "tB entry")

ss = ss.replace('\tkprintf("kernel_bootstrap: %s\\n", message);', '\tprintf("kernel_bootstrap: %s\\n", message);')

ss = ss.replace('\tkprintf("kernel_bootstrap_thread: %s\\n", message);', '\tprintf("kernel_bootstrap_thread: %s\\n", message);')

_e = "\tprintf(\"tB EARLY_BOOT out\\n\");\n"

assert ss.count(_e) == 1, ss.count(_e)

ss = ss.replace(_e, "\textern bool disableConsoleOutput;\n\tdisableConsoleOutput = TRUE;\n\tpiano_pstore_raw(\"R:eout\\n\", 7);\n" + _e + "\tpiano_pstore_raw(\"R:eout2\\n\", 8);\n", 1)

_en = "\tpiano_pstore_raw(\"R:entry\\n\", 8);\n"

assert ss.count(_en) == 0

_en = "\tpiano_dbg_kv(0x48, 0x4800);   /* probe43: kernel_bootstrap_thread entry */\n"

assert ss.count(_en) == 1

ss = ss.replace(_en, "\textern void piano_pstore_raw(const char *, int);\n" + _en + "\tpiano_pstore_raw(\"R:entry\\n\", 8);\n", 1)

(dst / "startup.c").write_text(ss)



_s3 = (dst / "startup.c").read_text()

_old3 = "\t(void) spllo();\n"

assert _s3.count(_old3) == 1, _s3.count(_old3)

_s3 = _s3.replace(_old3, "\textern void piano_gicv3_mask_timer(void);\n\tpiano_gicv3_mask_timer();\n\tpiano_pstore_raw(\"R:masked\\n\", 9);\n" + _old3, 1)

(dst / "startup.c").write_text(_s3)

print("ufs91 mask-before-spllo installed")



_s4 = (dst / "startup.c").read_text()

def _wrap4(anchor, tag):

    global _s4

    assert _s4.count(anchor) == 1, (tag, _s4.count(anchor))

    a = "\tpiano_pstore_raw(\"R:%s in\\n\", %d);\n" % (tag, len(tag) + 6)

    b = "\tpiano_pstore_raw(\"R:%s out\\n\", %d);\n" % (tag, len(tag) + 7)

    _s4 = _s4.replace(anchor, a + anchor + b, 1)

_wrap4("\tvm_set_restrictions(machine_info.max_cpus);\n", "vmr")

_wrap4("\tkperf_init_early();\n", "kperf")

_wrap4("\tbsd_init();\n", "bsd")

(dst / "startup.c").write_text(_s4)

print("ufs92 post-lockdown probes installed")



_s5 = (dst / "startup.c").read_text()

_old5 = "\tkperf_init_early();\n"

assert _s5.count(_old5) == 1, _s5.count(_old5)

_s5 = _s5.replace(_old5, "\textern void piano_pstore_hex(const char *, unsigned long long);\n\tpiano_pstore_hex(\"MAXCPU\", (unsigned long long)machine_info.max_cpus);\n\t/* ufs93: kperf skipped; ml_wait_max_cpus has no publisher yet */\n", 1)

(dst / "startup.c").write_text(_s5)

print("ufs93 kperf skip installed")



_s6 = (dst / "startup.c").read_text()

_old6 = "\tbsd_init();\n"

assert _s6.count(_old6) == 1, _s6.count(_old6)

_pre = ("\textern int ml_early_cpu_max_number(void);\n"

        "\textern void ml_set_max_cpus(unsigned int);\n"

        "\textern void piano_pstore_hex(const char *, unsigned long long);\n"

        "\tunsigned int _emax = (unsigned int)ml_early_cpu_max_number();\n"

        "\tunsigned int _mmax = (unsigned int)machine_info.max_cpus;\n"

        "\tunsigned int _mset = _mmax ? _mmax : (_emax + 1);\n"

        "\tpiano_pstore_hex(\"EMAX\", (unsigned long long)_emax);\n"

        "\tpiano_pstore_hex(\"MMAX\", (unsigned long long)_mmax);\n"

        "\tml_set_max_cpus(_mset);\n"

        "\tpiano_pstore_hex(\"MSET\", (unsigned long long)_mset);\n")

_s6 = _s6.replace(_old6, _pre + _old6, 1)

(dst / "startup.c").write_text(_s6)

print("ufs94 publish max_cpus installed")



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

print("ufs90 ordered raw probes installed")

print("ufs90 milestones", ss.count('pgm: '), "thread probes", ss.count('tB '))



_iso = (dst / "IOService.cpp").read_text()

_old = "\t\t\t\t\tif (!matchDeferred) {\n"

assert _iso.count(_old) == 1, _iso.count(_old)

_new = (

 "\t\t\t\t\t/* piano-ufs98: a driver that waits for IOBSD from start() cannot be started by\n"

 "\t\t\t\t\t * the IOResources match that will publish it: bsd_autoconf publishes IOBSD only\n"

 "\t\t\t\t\t * after this match returns, and here the match runs on the bsd_init thread, so\n"

 "\t\t\t\t\t * IOHDIXController::start parks the boot. Leave it unstarted; the IOBSD\n"

 "\t\t\t\t\t * publishResource() registers IOResources again and starts it then. */\n"

 "\t\t\t\t\tbool pianoDeferBSD = false;\n"

 "\t\t\t\t\tif ((this == gIOResources) && !getProperty(gIOBSDKey)) {\n"

 "\t\t\t\t\t\tconst char *pianoClass = inst->getMetaClass()->getClassName();\n"

 "\t\t\t\t\t\tif (pianoClass && !strcmp(pianoClass, \"IOHDIXController\")) pianoDeferBSD = true;\n"

 "\t\t\t\t\t}\n"

 "\t\t\t\t\tif (pianoDeferBSD) IOLog(\"piano:cfg defer IOHDIXController until IOBSD\\n\");\n"

 "\t\t\t\t\tif (!matchDeferred && !pianoDeferBSD) {\n")

_iso = _iso.replace(_old, _new, 1)

(dst / "IOService.cpp").write_text(_iso)

print("ufs98 defer IOHDIX until IOBSD installed")



_bd = (dst / "bsd_init.c").read_text()

_imports = "extern void piano_pstore_hex(const char *, unsigned long long);\n"

if _imports not in _bd:

    _seek = '#include <kern/startup.h>\n'

    assert _bd.count(_seek) == 1

    _bd = _bd.replace(_seek, _seek + _imports, 1)

_steps = [

 ("\tmac_policy_initbsd();\n", "\tmac_policy_initbsd();\n\tkprintf(\"bsd99: after mac_policy_initbsd thread=%p\\n\", (void *) current_thread());\n"),

 ("\tstruct pgrp *pgrp0 = pgrp_alloc(0, PGRP_REF_NONE);\n", "\tstruct pgrp *pgrp0 = pgrp_alloc(0, PGRP_REF_NONE);\n\tkprintf(\"bsd99: after session/pgrp alloc thread=%p\\n\", (void *) current_thread());\n"),

 ("\tproc_list_unlock();\n", "\tproc_list_unlock();\n\tkprintf(\"bsd99: after proc_list_unlock thread=%p\\n\", (void *) current_thread());\n"),

 ("\tproc_set_task(kernproc, kernel_task);\n", "\tproc_set_task(kernproc, kernel_task);\n\tkprintf(\"bsd99: after proc_set_task thread=%p\\n\", (void *) current_thread());\n"),

 ("\tproc_update_creds_onproc(kernproc, vfs_context0.vc_ucred);\n", "\tproc_update_creds_onproc(kernproc, vfs_context0.vc_ucred);\n\tkprintf(\"bsd99: after proc_update_creds thread=%p\\n\", (void *) current_thread());\n"),

]

for _o, _n in _steps:

    assert _bd.count(_o) == 1, (_o, _bd.count(_o))

    _bd = _bd.replace(_o, _n, 1)

(dst / "bsd_init.c").write_text(_bd)

print("ufs99 bsd_init thread probes installed")

_iso2 = (dst / "IOService.cpp").read_text()

_cfg = "\tif (this == gIOResources) IOLog(\"piano:cfg enter\\n\");\n"

assert _iso2.count(_cfg) == 1

_iso2 = _iso2.replace(_cfg, "\tif (this == gIOResources) IOLog(\"piano:cfg enter thread=%p\\n\", (void *) current_thread());\n", 1)

(dst / "IOService.cpp").write_text(_iso2)

print("ufs99 match thread probe installed")



_mb = (root / "src/security/mac_base.c").read_text()

_anchor = "void\nmac_policy_initbsd(void)\n{"

assert _mb.count(_anchor) == 1

_mb = _mb.replace(_anchor,

 "static struct mac_policy_conf *mac101_deferred[16];\n"

 "static int mac101_deferred_count;\n"

 "\n"

 "static void\n"

 "mac101_initbsd_thread(void *param, wait_result_t wr)\n"

 "{\n"

 "\tstruct mac_policy_conf *mpc = (struct mac_policy_conf *)param;\n"

 "\tprintf(\"mac101: initbsd %s thread run thread=%p\\n\", mpc->mpc_name, (void *)current_thread());\n"

 "\t(*(mpc->mpc_ops->mpo_policy_initbsd))(mpc);\n"

 "\tprintf(\"mac101: initbsd %s thread done thread=%p\\n\", mpc->mpc_name, (void *)current_thread());\n"

 "}\n"

 "\n" + _anchor, 1)

_old_mb = "\t\t\t(*(mpc->mpc_ops->mpo_policy_initbsd))(mpc);\n"

assert _mb.count(_old_mb) == 1, _mb.count(_old_mb)

_mb = _mb.replace(_old_mb,

 "\t\t\tprintf(\"mac101: initbsd %s thread=%p\\n\", mpc->mpc_name, (void *) current_thread());\n"

 "\t\t\tif (strcmp(mpc->mpc_name, \"AMFI\") == 0) {\n"

 "\t\t\t\tif (mac101_deferred_count < 16) {\n"

 "\t\t\t\t\tmac101_deferred[mac101_deferred_count++] = mpc;\n"

 "\t\t\t\t}\n"

 "\t\t\t\tprintf(\"mac101: defer initbsd %s\\n\", mpc->mpc_name);\n"

 "\t\t\t} else {\n"

 "\t\t\t\t(*(mpc->mpc_ops->mpo_policy_initbsd))(mpc);\n"

 "\t\t\t\tprintf(\"mac101: initbsd %s returned\\n\", mpc->mpc_name);\n"

 "\t\t\t}\n", 1)

_tail = "\tmac_policy_release_exclusive();\n}\n\n/*\n * After a policy has been loaded"

assert _mb.count(_tail) == 1

_mb = _mb.replace(_tail,

 "\tmac_policy_release_exclusive();\n"

 "\t{\n"

 "\t\tint _i;\n"

 "\t\tfor (_i = 0; _i < mac101_deferred_count; _i++) {\n"

 "\t\t\tthread_t _th = NULL;\n"

 "\t\t\tkern_return_t _kr = kernel_thread_start(mac101_initbsd_thread, mac101_deferred[_i], &_th);\n"

 "\t\t\tprintf(\"mac101: spawn %s kr=%d\\n\", mac101_deferred[_i]->mpc_name, _kr);\n"

 "\t\t\tif (_th != NULL) thread_deallocate(_th);\n"

 "\t\t}\n"

 "\t\tmac101_deferred_count = 0;\n"

 "\t}\n"

 "}\n\n/*\n * After a policy has been loaded", 1)

_want = "#include <kern/sched_prim.h>\n"

assert _mb.count(_want) == 1

if "#include <kern/thread.h>" not in _mb:

    _mb = _mb.replace(_want, _want + "#include <kern/thread.h>\n", 1)

(dst / "mac_base.c").write_text(_mb)

print("ufs101 defer AMFI initbsd installed")

import shutil as _sh103

_sh103.copy2(root / "src/osfmk/arm64/machine_routines.c", dst / "machine_routines.c")

_mr = (dst / "machine_routines.c").read_text()

_old = """static void

piano_reset_tick(thread_call_param_t p0 __unused, thread_call_param_t p1 __unused)

{

\u0009uint64_t now;

\u0009absolutetime_to_nanoseconds(mach_absolute_time(), &now);

\u0009if (now >= piano_reset_after_ns) {

\u0009\u0009printf("piano-reset-after: %llu s reached, PSCI SYSTEM_RESET\\n", piano_reset_after_ns / NSEC_PER_SEC);

\u0009\u0009delay(200000);

\u0009\u0009piano_psci_reset();

\u0009\u0009return;   /* still here: the watchdog (no more pets) takes the tablet down within 32 s */

\u0009}

\u0009piano_watchdog_ping();

\u0009uint64_t deadline;

\u0009clock_interval_to_deadline(10, NSEC_PER_SEC, &deadline);

\u0009thread_call_enter_delayed(piano_reset_call, deadline);

}

"""

assert _mr.count(_old) == 1, _mr.count(_old)

_new = """static void

piano_reset_spin(void *param __unused, wait_result_t wr __unused)

{

\u0009uint32_t beats = 0;

\u0009printf("piano-reset: spin ticker run thread=%p\\n", (void *)current_thread());

	{ extern void piano_gicv3_init(void); extern volatile uint8_t *piano_gic_all_rd;

	  uint64_t _cfrq; volatile uint8_t *_g; uint32_t _b27 = 1u << 27;

	  piano_gicv3_init();

	  __asm__ volatile("msr daifset, #3"); /* stay masked through the sweep */

	  __builtin_arm_wsr64("S3_0_C12_C12_7", 1);

	  __builtin_arm_wsr64("S3_0_C4_C6_0", 0xff);

	  __asm__ volatile("mrs %0, cntfrq_el0" : "=r"(_cfrq));

	  _g = piano_gic_all_rd;

	  if (_g == NULL) { printf("piano-reset: s114 sweep no map\\n"); }

	  else { for (uint32_t _f = 0; _f < 8; _f++) {

	      volatile uint8_t *_ff = _g + (uint64_t)_f * 0x40000ULL; uint32_t _tl = *(volatile uint32_t *)(_ff + 8);

	      if (_tl == 0xffffffffu) { printf("piano-reset: s114 sweep end %u\\n", _f); break; }

	      { uint32_t _wk = *(volatile uint32_t *)(_ff + 0x14); *(volatile uint32_t *)(_ff + 0x14) = _wk & ~2u; }

	      __builtin_arm_dmb(0xb);

	      *(volatile uint32_t *)(_ff + 0x10080) |= _b27;

	      *(volatile uint8_t *)(_ff + 0x10400 + 27) = 0xa0;

	      *(volatile uint32_t *)(_ff + 0x10100) |= _b27;

	      printf("piano-reset: s114 fr %u typer %x en %x\\n", _f, _tl, *(volatile uint32_t *)(_ff + 0x10100));

	    } }

	  __builtin_arm_wsr64("CNTV_TVAL_EL0", _cfrq / 64);

	  __builtin_arm_wsr64("CNTV_CTL_EL0", 1);

	  __builtin_arm_isb(ISB_SY);

	  __builtin_arm_wsr64("S3_0_C12_C12_7", 1);

	  extern uint64_t piano_gic_irqs; extern void rtclock_intr(unsigned int);

	  uint64_t _ticks = 0;

	  for (;;) {

	    uint64_t _st, _w, _iar;

	    __builtin_arm_wsr64("CNTV_TVAL_EL0", _cfrq / 1000);

	    __builtin_arm_wsr64("CNTV_CTL_EL0", 1);

	    __builtin_arm_isb(ISB_SY);

	    clock_interval_to_deadline(5, 1000000, &_w);

	    do { _st = __builtin_arm_rsr64("CNTV_CTL_EL0"); } while (((_st & 4) == 0) && (mach_absolute_time() < _w));

	    _iar = __builtin_arm_rsr64("S3_0_C12_C12_0");

	    if ((_iar & 0xffffffu) < 1020u) {

	      __builtin_arm_wsr64("S3_0_C12_C12_1", _iar);

	      __builtin_arm_isb(ISB_SY);

	    }

	    __builtin_arm_wsr64("CNTV_CTL_EL0", 2);

	    __builtin_arm_isb(ISB_SY);

	    if ((_iar & 0xffffffu) == 27u) { piano_gic_irqs++; rtclock_intr(0); }

	    _ticks++;

	    piano_watchdog_ping();

	    if ((_ticks <= 8) || ((_ticks % 1000u) == 0u)) {

	      uint64_t _now; absolutetime_to_nanoseconds(mach_absolute_time(), &_now);

	      printf("piano-reset: s117 tick %llu iar %llx irq %llu now %llu\\n", _ticks, _iar, piano_gic_irqs, _now);

	    }

	    uint64_t _now2; absolutetime_to_nanoseconds(mach_absolute_time(), &_now2);

	    if (_now2 >= piano_reset_after_ns) {

	      printf("piano-reset-after: %llu s reached, PSCI SYSTEM_RESET\\n", piano_reset_after_ns / NSEC_PER_SEC);

	      delay(200000);

	      piano_psci_reset();

	    }

	  }

\t}

\u0009for (;;) {

\u0009\u0009uint64_t now;

\u0009\u0009absolutetime_to_nanoseconds(mach_absolute_time(), &now);

\u0009\u0009if (now >= piano_reset_after_ns) {

\u0009\u0009\u0009printf("piano-reset-after: %llu s reached, PSCI SYSTEM_RESET\\n", piano_reset_after_ns / NSEC_PER_SEC);

\u0009\u0009\u0009delay(200000);

\u0009\u0009\u0009piano_psci_reset();

\u0009\u0009\u0009/* firmware refused: keep petting, the watchdog stays the backstop */

\u0009\u0009}

\u0009\u0009piano_watchdog_ping();

\u0009\u0009if ((++beats % 3u) == 0u) {

\u0009\u0009\u0009printf("piano-reset: spin %llu s\\n", now / NSEC_PER_SEC);

\u0009\u0009}

\u0009\u0009uint64_t deadline;

\u0009\u0009clock_interval_to_deadline(10, NSEC_PER_SEC, &deadline);

\u0009\u0009uint64_t slice;

\u0009\u0009clock_interval_to_deadline(1, NSEC_PER_SEC, &slice);

\u0009\u0009while (mach_absolute_time() < deadline) {

\u0009\u0009\u0009if (mach_absolute_time() >= slice) {

\u0009\u0009\u0009\u0009__asm__ volatile(\"yield\");

\u0009\u0009\u0009\u0009clock_interval_to_deadline(1, NSEC_PER_SEC, &slice);

\u0009\u0009\u0009}

\u0009\u0009}

\u0009}

}



static void

piano_reset_tick(thread_call_param_t p0 __unused, thread_call_param_t p1 __unused)

{

\u0009static bool piano_reset_started;

\u0009if (piano_reset_started) {

\u0009\u0009return;

\u0009}

\u0009piano_reset_started = true;

\u0009piano_watchdog_ping();

\u0009thread_t th = NULL;

\u0009kern_return_t kr = kernel_thread_start(piano_reset_spin, NULL, &th);

\u0009printf("piano-reset: spin ticker start kr=%d\\n", kr);

\u0009if (th != NULL) {

\u0009\u0009thread_deallocate(th);

\u0009}

\u0009if (kr != KERN_SUCCESS) {

\u0009\u0009uint64_t deadline;

\u0009\u0009clock_interval_to_deadline(10, NSEC_PER_SEC, &deadline);

\u0009\u0009thread_call_enter_delayed(piano_reset_call, deadline);

\u0009}

}

"""

_mr = _mr.replace(_old, _new, 1)

(dst / "machine_routines.c").write_text(_mr)

print("ufs117 poll and advance rtclock with irq masked")

objs = [build('/security/mac_base.c'), build("/iokit/bsddev/IOKitBSDInit.cpp")

, build('/iokit/Kernel/IOService.cpp'), build('/osfmk/kern/clock.c'), build('/bsd/skywalk/mem/skmem.c'), build('/bsd/skywalk/core/skywalk.c'), build('/bsd/net/dlil.c'), build('/bsd/net/dlil_subr.c'), build('/bsd/net/dlil_input.c'), build('/bsd/kern/bsd_init.c'), build('/osfmk/prng/prng_random.c'), build('/osfmk/prng/entropy.c'), build('/libsa/bootstrap.cpp'), build('/osfmk/arm/arm_init.c'), build('/bsd/kern/kern_newsysctl.c'), build('/osfmk/arm64/sleh.c'), build('/libkern/c++/OSKext.cpp'), build('/libkern/c++/OSRuntime.cpp'), build('/pexpert/arm/pe_init.c'), build('/osfmk/console/serial_console.c'), build('/bsd/pthread/pthread_shims.c'), build('/osfmk/kern/startup.c'), build('/iokit/Kernel/IOStartIOKit.cpp'), build('/osfmk/arm64/machine_routines.c')]

kept = [dst / "cswitch.o"]

kf = dst / "kernel.files"

lines = kf.read_text().splitlines()

for obj in objs + kept:

    repl = 0

    for i, x in enumerate(lines):

        if pathlib.Path(x).name == obj.name or (pathlib.Path(x).stem == pathlib.Path(obj).stem and pathlib.Path(x).suffix in ('.cpo', '.o')):

            lines[i] = str(obj); repl += 1

    assert repl == 1, (obj, repl)

kf.write_text("\n".join(lines) + "\n")

link = json.loads((dst / "link.json").read_text())

newlink = []

for a2 in link:

    if a2.startswith("/"):

        a2 = a2.replace(str(src), str(dst)).replace("/var/folders/s0/0m27h1wx2_v4zz11d66_hpxm0000gn/T/piano-hmac-stages-tfw540i3", str(dst))

        for obj in objs + kept:

            if pathlib.Path(a2).stem == pathlib.Path(obj).stem and pathlib.Path(a2).suffix in (".cpo", ".o"): a2 = str(obj)

            elif pathlib.Path(a2).name == obj.name: a2 = str(obj)

    newlink.append(a2)

_instr=pathlib.Path("/private/tmp/piano-corecrypto-instr48/libcorecrypto_kernel_noasm-namespaced.a")

assert _instr.exists()

newlink=[str(_instr) if "libcorecrypto_kernel_noasm-namespaced.a" in a2 else a2 for a2 in newlink]

if "-o" in newlink: newlink[newlink.index("-o") + 1] = str(dst / "kernel.macho")

r = subprocess.run(newlink, cwd=str(dst), capture_output=True, text=True)

print("link rc", r.returncode)

if r.stderr: print(r.stderr[-3000:])

if r.returncode: sys.exit(1)

k = dst / "kernel.macho"

print("kernel", k.stat().st_size, hashlib.sha256(k.read_bytes()).hexdigest())



