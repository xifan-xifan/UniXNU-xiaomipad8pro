import pathlib
src = pathlib.Path("/private/tmp/mkpaclr105.py").read_text()
src = src.replace("/private/tmp/piano-paclr105", "/private/tmp/piano-paclr106")
src = src.replace("piano-ufs105.kc", "piano-ufs106.kc")
anchor = '(dst / "sleh.c").write_text(ssrc)\n'
assert src.count(anchor) == 1, src.count(anchor)
patch = r'''_ss2 = (dst / "sleh.c").read_text()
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
print("ufs106 gic timer irq installed", len(_ss2))
'''
src = src.replace(anchor, anchor + patch, 1)
src = src.replace('ufs105 ast-yield reset ticker installed', 'ufs106 gic timer irq installed')
pathlib.Path("/private/tmp/mkpaclr106.py").write_text(src)
print("wrote mkpaclr106.py", len(src))
