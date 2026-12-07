import pathlib
src = pathlib.Path("/private/tmp/mkpaclr101.py").read_text()
src = src.replace("/private/tmp/piano-paclr101", "/private/tmp/piano-paclr103")
anchor2 = "if suffix.endswith('/iokit/Kernel/IOService.cpp')"
assert src.count(anchor2) == 1
src = src.replace(anchor2, "if suffix.endswith('/osfmk/arm64/machine_routines.c'):\n        out.append('-DXNU_VM_GUEST=1')\n    " + anchor2, 1)
anchor = "objs = [build('/security/mac_base.c')"
assert src.count(anchor) == 1
inject = r'''import shutil as _sh103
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
\u0009\u0009while (mach_absolute_time() < deadline) {
\u0009\u0009\u0009__asm__ volatile("yield");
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
print("ufs103 spin reset ticker installed")
'''
src = src.replace(anchor, inject + anchor, 1)
old_objs_tail = "build('/iokit/Kernel/IOStartIOKit.cpp')]"
assert src.count(old_objs_tail) == 1
src = src.replace(old_objs_tail, "build('/iokit/Kernel/IOStartIOKit.cpp'), build('/osfmk/arm64/machine_routines.c')]", 1)
pathlib.Path("/private/tmp/mkpaclr103.py").write_text(src)
print("wrote mkpaclr103.py")
