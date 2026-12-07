import pathlib
src = pathlib.Path("/private/tmp/mkpaclr108.py").read_text()
src = src.replace("/private/tmp/piano-paclr108", "/private/tmp/piano-paclr109")
src = src.replace("piano-ufs108.kc", "piano-ufs109.kc")
lines = src.split("\n")
# 1. ticker: pure spin instead of the fatal AST_YIELD
keep = []
i = 0
for l in lines:
    if "thread_block_reason(THREAD_CONTINUE_NULL, NULL, AST_YIELD);" in l:
        l = '\\u0009\\u0009\\u0009\\u0009__asm__ volatile(\\"yield\\");'
    if "printf(\\\"piano-reset: spin %llu s\\\\n\\\", now / NSEC_PER_SEC);" in l:
        keep.append(l)
        l = '\\u0009\\u0009\\u0009printf(\\"piano-reset: hppir1 %llx grp1 %llx ctl %llx\\\\n\\", __builtin_arm_rsr64(\\"S3_0_C12_C12_2\\"), __builtin_arm_rsr64(\\"S3_0_C12_C12_7\\"), __builtin_arm_rsr64(\\"CNTV_CTL_EL0\\"));'
    keep.append(l)
src = "\n".join(keep)
# 2. media walk: spin instead of the dead IOSleep
assert src.count("\tIOSleep(3000);") == 1
src = src.replace("\tIOSleep(3000);", "\t{ uint64_t _wd; extern void piano_watchdog_ping(void); clock_interval_to_deadline(3, NSEC_PER_SEC, &_wd); while (mach_absolute_time() < _wd) { piano_watchdog_ping(); } }", 1)
src = src.replace("ufs108 per-cpu gic in ticker", "ufs109 spin ticker and media walk")
pathlib.Path("/private/tmp/mkpaclr109.py").write_text(src)
print("wrote mkpaclr109.py")
