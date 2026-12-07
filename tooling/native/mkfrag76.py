import pathlib, sys
src = pathlib.Path(r"tooling/native/paclr75-gic.frag").read_text().replace("\r\n", "\n")
def rep(old, new, tag):
    global src
    assert old in src, "missing: " + tag
    src = src.replace(old, new, 1)

rep("#define PIANO_GICD_ENGRP       (1u << 0)",
    "#define PIANO_GICD_ENGRP       (1u << 1)", "engrp")

old_dist = """	if (!dist_done) {
		uint32_t want = ctlr | PIANO_GICD_ARE_NS | PIANO_GICD_ENGRP;
		*(volatile uint32_t *)(gicd + PIANO_GICD_CTLR) = want;
		__builtin_arm_isb(ISB_SY);
		dist_done = 1;
		printf("pg: dist %x -> %x\\n", ctlr,
		    *(volatile uint32_t *)(gicd + PIANO_GICD_CTLR));
	}"""
new_dist = """	if (!dist_done) {
		/* ArmCpu::initDistributor(): drop both group enables, wait for
		 * RWP, then ARE_NS only; enableGic() adds 0x12 later.
		 */
		uint32_t c0 = *(volatile uint32_t *)(gicd + PIANO_GICD_CTLR);
		uint32_t nspi;
		*(volatile uint32_t *)(gicd + PIANO_GICD_CTLR) = c0 & ~3u;
		for (i = 0; i < 1000000u; i++) {
			if ((*(volatile uint32_t *)(gicd + PIANO_GICD_CTLR) & (1u << 31)) == 0) {
				break;
			}
		}
		*(volatile uint32_t *)(gicd + PIANO_GICD_CTLR) =
		    (c0 & ~3u) | PIANO_GICD_ARE_NS;
		for (i = 0; i < 1000000u; i++) {
			if ((*(volatile uint32_t *)(gicd + PIANO_GICD_CTLR) & (1u << 31)) == 0) {
				break;
			}
		}
		nspi = ((*(volatile uint32_t *)(gicd + 4) & 31u) + 1u) * 32u;
		for (i = 32; i < nspi && i < 1020u; i += 32u) {
			*(volatile uint32_t *)(gicd + 0x180u + i / 8u) = 0xffffffffu;
		}
		dist_done = 1;
		printf("pg: dist %x -> %x nspi %u\\n", c0,
		    *(volatile uint32_t *)(gicd + PIANO_GICD_CTLR), nspi);
	}"""
rep(old_dist, new_dist, "dist")

old_grp = """	if (irq_mode) {
		*(volatile uint32_t *)(rd + PIANO_GICR_IGROUPR0) |=
		    *(volatile uint32_t *)(rd + PIANO_GICR_IGROUPR0) | bit;
	} else {
		*(volatile uint32_t *)(rd + PIANO_GICR_IGROUPR0) &=
		    ~bit;
	}
	*(volatile uint32_t *)(rd + PIANO_GICR_ICFGR1) &=
	    ~(3u << ((PIANO_TIMER_INTID - 16u) * 2u));
	*(volatile uint8_t *)(rd + PIANO_GICR_IPRIORITYR + PIANO_TIMER_INTID) = 0xa0;
	*(volatile uint32_t *)(rd + PIANO_GICR_ISENABLER0) = bit;"""
new_grp = """	/* ArmCpu::wakeRedistributor()/enableGic() sequence: disable all
	 * PPIs and SGIs, put them in one group, clear the active state, then
	 * enable SGI 0 and PPI 27. Priorities 0x80 for INTIDs 0..31.
	 */
	{
		*(volatile uint32_t *)(rd + PIANO_GICR_SGI + 0x180u) = 0xffffffffu;
		*(volatile uint32_t *)(rd + PIANO_GICR_IGROUPR0) =
		    irq_mode ? 0xffffffffu : 0u;
		*(volatile uint32_t *)(rd + PIANO_GICR_SGI + 0xd00u) = 0u;
		*(volatile uint32_t *)(rd + PIANO_GICR_SGI + 0x280u) = 0xffffffffu;
		for (i = 0; i < 8u; i++) {
			*(volatile uint32_t *)(rd + PIANO_GICR_IPRIORITYR + i * 4u) =
			    0x80808080u;
		}
		*(volatile uint32_t *)(rd + PIANO_GICR_ISENABLER0) = bit | 1u;
	}"""
rep(old_grp, new_grp, "gicr-group")

rep("""		__builtin_arm_wsr64("S3_0_C12_C12_3", 0); /* ICC_BPR1_EL1 */""",
    """		__builtin_arm_wsr64("S3_0_C12_C12_3", 0); /* ICC_BPR1_EL1 */
		*(volatile uint32_t *)(gicd + PIANO_GICD_CTLR) |= 0x12u;
		__builtin_arm_dmb(0xb);""", "distenable")

old_probe = """	ctl = __builtin_arm_rsr64("CNTV_CTL_EL0");
	w0 = *(volatile uint32_t *)(rd + PIANO_GICR_WAKER);"""
new_probe = """	ctl = __builtin_arm_rsr64("CNTV_CTL_EL0");
	/* fiq_context_init() sets only ENABLE; the deadline is whatever CVAL
	 * holds. Force a short one so PPI 27 must assert if the route exists.
	 */
	__builtin_arm_wsr64("CNTV_TVAL_EL0", 40000);	/* ~2 ms */
	__builtin_arm_isb(ISB_SY);
	w0 = *(volatile uint32_t *)(rd + PIANO_GICR_WAKER);"""
rep(old_probe, new_probe, "probe-tval")

old_print = """	printf("pgp: ctl %llx w %x->%x pnd %x->%x hp %llx sre %llx irq %llu\\n",
	    ctl, w0, w1, p0, p1, hppir, sre, piano_gic_irqs);"""
new_print = """	printf("pgp: ctl %llx w %x->%x pnd %x->%x hp %llx sre %llx irq %llu\\n",
	    ctl, w0, w1, p0, p1, hppir, sre, piano_gic_irqs);
	printf("pgp: ctl2 %llx cval %llx cnt %llx ig1 %llx ig0 %llx irq %llu\\n",
	    __builtin_arm_rsr64("CNTV_CTL_EL0"),
	    __builtin_arm_rsr64("CNTV_CVAL_EL0"),
	    __builtin_arm_rsr64("CNTVCT_EL0"),
	    __builtin_arm_rsr64("S3_0_C12_C12_7"),
	    __builtin_arm_rsr64("S3_0_C12_C12_6"),
	    piano_gic_irqs);"""
rep(old_print, new_print, "probe-print")

pathlib.Path(r"tooling/native/paclr76-gic.frag").write_text(src.replace("\n", "\r\n"), newline="")
print("ok", len(src))
