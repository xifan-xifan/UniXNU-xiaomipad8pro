/* piano (SM8750): GICv3 bring-up for the architected timer (paclr73).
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

static uint64_t piano_gic_irqs;
static volatile uint8_t *piano_gic_rd;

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
}
/* Runs after fiq_context_init(TRUE) enabled CNTV_CTL_EL0: is PPI 27 pending,
 * and does the CPU interface see it?
 */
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
	/* fiq_context_init() sets only ENABLE; nothing arms CVAL yet. Force a
	 * short deadline so PPI 27 must assert if the route exists at all.
	 */
	__builtin_arm_wsr64("CNTV_TVAL_EL0", 40000);	/* ~2 ms at 19.2 MHz */
	__builtin_arm_isb(ISB_SY);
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
}