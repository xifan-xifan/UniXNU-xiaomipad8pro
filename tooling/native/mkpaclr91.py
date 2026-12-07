import pathlib
s = pathlib.Path('/private/tmp/paclr90-build.py').read_text()
s = s.replace('/private/tmp/piano-paclr90', '/private/tmp/piano-paclr91')
s = s.replace('/private/tmp/paclr90', '/private/tmp/paclr91')
s = s.replace("'paclr90 gic patch'", "'paclr91 gic patch'")

old = "void\npiano_gicv3_probe(void)\n{\n"
assert s.count(old) == 1, s.count(old)
new = r'''#define PIANO_GICR_ICENABLER0 (PIANO_GICR_SGI + 0x0180u)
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
'''
s = s.replace(old, new, 1)

step = r'''
_s3 = (dst / "startup.c").read_text()
_old3 = "\t(void) spllo();\n"
assert _s3.count(_old3) == 1, _s3.count(_old3)
_s3 = _s3.replace(_old3, "\textern void piano_gicv3_mask_timer(void);\n\tpiano_gicv3_mask_timer();\n\tpiano_pstore_raw(\"R:masked\\n\", 9);\n" + _old3, 1)
(dst / "startup.c").write_text(_s3)
print("ufs91 mask-before-spllo installed")
'''
anchor = '(dst / "startup.c").write_text(ss)\n'
assert s.count(anchor) == 1, s.count(anchor)
s = s.replace(anchor, anchor + step, 1)
pathlib.Path('/private/tmp/paclr91-build.py').write_text(s)
print('wrote mkpaclr91.py', len(s))


