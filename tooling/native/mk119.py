from pathlib import Path
src = Path('/private/tmp/mkpaclr118.py')
with src.open('r', newline='') as f:
    s = f.read()
s = s.replace('/private/tmp/piano-paclr118', '/private/tmp/piano-paclr119')
s = s.replace('piano-ufs118.kc', 'piano-ufs119.kc')
patch_code = r'''
_rt = dst / "rtclock.c"
shutil.copy2(root / "src/osfmk/arm/rtclock.c", _rt)
_t = _rt.read_text()
_a = "void\nrtclock_intr(__unused unsigned int is_user_context)\n{\n"
_b = "void\nrtclock_intr(__unused unsigned int is_user_context)\n{\n\tstatic unsigned s119_n; if (s119_n < 2) printf(\"piano-reset: s119 rt enter %u\\n\", s119_n);\n"
assert _t.count(_a) == 1, ("rt enter", _t.count(_a))
_t = _t.replace(_a, _b, 1)
_a = "\tk27_stall_tick(abstime);"
_b = "\tif (s119_n < 2) printf(\"piano-reset: s119 rt stall begin\\n\");\n\tk27_stall_tick(abstime);\n\tif (s119_n < 2) printf(\"piano-reset: s119 rt stall end\\n\");"
assert _t.count(_a) == 1, ("rt stall", _t.count(_a))
_t = _t.replace(_a, _b, 1)
_a = "\t/* call the generic etimer */\n\ttimer_intr(user_mode, pc);\n}"
_b = "\t/* call the generic etimer */\n\tif (s119_n < 2) printf(\"piano-reset: s119 rt timer begin\\n\");\n\ttimer_intr(user_mode, pc);\n\tif (s119_n < 2) printf(\"piano-reset: s119 rt timer end\\n\");\n\ts119_n++;\n}"
assert _t.count(_a) == 1, ("rt timer", _t.count(_a))
_t = _t.replace(_a, _b, 1)
_rt.write_text(_t)
_at = dst / "arm_timer.c"
shutil.copy2(root / "src/osfmk/arm/arm_timer.c", _at)
_t = _at.read_text()
_a = "timer_intr(__unused int inuser, __unused uint64_t iaddr)\n{\n"
_b = "timer_intr(__unused int inuser, __unused uint64_t iaddr)\n{\n\tstatic unsigned s119_n;\n\tif (s119_n < 2) printf(\"piano-reset: s119 at enter\\n\");\n"
assert _t.count(_a) == 1, ("at enter", _t.count(_a))
_t = _t.replace(_a, _b, 1)
_a = "\tif (mytimer->deadline <= abstime) {"
_b = "\tif (s119_n < 2) printf(\"piano-reset: s119 at queue begin\\n\");\n\tif (mytimer->deadline <= abstime) {"
assert _t.count(_a) == 1, ("at queue", _t.count(_a))
_t = _t.replace(_a, _b, 1)
_a = "\tprocessor = PERCPU_GET_RELATIVE(processor, cpu_data, cpu_data_ptr);"
_b = "\tif (s119_n < 2) printf(\"piano-reset: s119 at queue end\\n\");\n\tprocessor = PERCPU_GET_RELATIVE(processor, cpu_data, cpu_data_ptr);\n\tif (s119_n < 2) printf(\"piano-reset: s119 at running begin\\n\");"
assert _t.count(_a) == 1, ("at running", _t.count(_a))
_t = _t.replace(_a, _b, 1)
_a = "\t(void)running_timers_expire(processor, abstime);"
_b = "\t(void)running_timers_expire(processor, abstime);\n\tif (s119_n < 2) printf(\"piano-reset: s119 at running end\\n\");"
assert _t.count(_a) == 1, ("at running end", _t.count(_a))
_t = _t.replace(_a, _b, 1)
_a = "\ttimer_resync_deadlines();\n}"
_b = "\tif (s119_n < 2) printf(\"piano-reset: s119 at resync begin\\n\");\n\ttimer_resync_deadlines();\n\tif (s119_n < 2) printf(\"piano-reset: s119 at resync end\\n\");\n\ts119_n++;\n}"
assert _t.count(_a) == 1, ("at resync", _t.count(_a))
_t = _t.replace(_a, _b, 1)
_at.write_text(_t)
'''
anchor = "objs = [build('/security/mac_base.c')"
assert s.count(anchor) == 1, s.count(anchor)
s = s.replace(anchor, patch_code + "\n" + "objs = [build('/osfmk/arm/rtclock.c'), build('/osfmk/arm/arm_timer.c'), build('/security/mac_base.c')", 1)
with open('/private/tmp/mkpaclr119.py', 'w', newline='') as f:
    f.write(s)
print('wrote mkpaclr119.py', len(s))
