import pathlib
src = pathlib.Path("/private/tmp/mkpaclr110.py").read_text()
src = src.replace("/private/tmp/piano-paclr110", "/private/tmp/piano-paclr111")
src = src.replace("piano-ufs110.kc", "piano-ufs111.kc")
# the ufs110 sample window (100 ms) ended before the 125 ms tval deadline ever expired
assert src.count("_cfrq / 8") == 1
src = src.replace("_cfrq / 8", "_cfrq / 16")
assert src.count("_i < 10;") == 1
src = src.replace("_i < 10;", "_i < 20;")
assert src.count("piano-reset: hppir1[%d] %llx ctl %llx") == 1
src = src.replace("piano-reset: hppir1[%d] %llx ctl %llx", "piano-reset: s111[%d] hppir1 %llx ctl %llx cval %llx cnt %llx")
assert src.count('__builtin_arm_rsr64("CNTV_CTL_EL0")); }') == 1
src = src.replace('__builtin_arm_rsr64("CNTV_CTL_EL0")); }', '__builtin_arm_rsr64("CNTV_CTL_EL0"), __builtin_arm_rsr64("CNTV_CVAL_EL0"), __builtin_arm_rsr64("CNTVCT_EL0")); }')
# the spin in front of the media walk starved the kext threads; go back to a real sleep
spin = "{ uint64_t _wd; extern void piano_watchdog_ping(void); clock_interval_to_deadline(3, NSEC_PER_SEC, &_wd); while (mach_absolute_time() < _wd) { piano_watchdog_ping(); } }"
assert src.count(spin) == 1
src = src.replace(spin, "IOSleep(3000);")
src = src.replace("ufs110 arm arch timer in ticker", "ufs111 long sample after tval")
pathlib.Path("/private/tmp/mkpaclr111.py").write_text(src)
print("wrote mkpaclr111.py", len(src))
