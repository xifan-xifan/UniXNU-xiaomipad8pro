/* piano (SM8750): GICv3 bring-up for the architected timer.
 *
 * XNU's arm64 interrupt stubs are complete: sleh_fiq() classifies with
 * ml_get_timer_pending() and calls rtclock_intr(TRUE). What is missing on
 * this platform is an interrupt controller setup, because the kext set has
 * no ArmCpu equivalent. pexpert/arm/pe_fiq.c shows the upstream shape, but it
 * hardcodes Apple's redistributor stride and a /arm-io/gic node; the values
 * here come from the SM8750 device tree (GICD 0x16000000, GICR 0x16080000,
 * stride 0x40000).
 *
 * The distributor may be in a single security state (DS=1). Then group 0
 * does not exist, the timer is a group 1 interrupt and arrives as IRQ, so a
 * handler drains ICC_IAR1_EL1 and calls rtclock_intr(FALSE). With DS=0 the
 * timer is put in group 0 and arrives as FIQ on the existing path.
 * Boot args: piano-gic=0 disables everything; piano-gic-irq=0/1 forces the
 * delivery mode and defaults to the DS bit.
 */
#define PIANO_GICD_PHYS   0x16000000ULL
#define PIANO_GICR_PHYS   0x16080000ULL
#define PIANO_GICR_STRIDE 0x40000ULL
#define PIANO_GICR_FRAMES 8
#define PIANO_GICD_CTLR        0x0000u
#define PIANO_GICD_ENGRP0      (1u << 0)
#define PIANO_GICD_ENGRP1NS    (1u << 1)
#define PIANO_GICD_ARE_NS      (1u << 4)
#define PIANO_GICD_DS          (1u << 6)
#define PIANO_GICR_TYPER       0x0008u
#define PIANO_GICR_WAKER       0x0014u
#define PIANO_GICR_SGI         0x10000u
#define PIANO_GICR_IGROUPR0    (PIANO_GICR_SGI + 0x0080u)
#define PIANO_GICR_ISENABLER0  (PIANO_GICR_SGI + 0x0100u)
#define PIANO_GICR_IPRIORITYR  (PIANO_GICR_SGI + 0x0400u)
#define PIANO_GICR_ICFGR1      (PIANO_GICR_SGI + 0x0C04u)
#define PIANO_TIMER_INTID      27u

static uint64_t piano_gic_irqs;
static uint64_t piano_gic_other;

static void
piano_gic_irq_handler(void *target __unused, void *refCon __unused,
    void *nub __unused, int source __unused)
{
	uint64_t iar = __builtin_arm_rsr64("S3_0_C12_C12_0"); /* ICC_IAR1_EL1 */
	uint32_t id = (uint32_t)(iar & 0xffffffu);

	if (id == PIANO_TIMER_INTID) {
		piano_gic_irqs++;
		if (piano_gic_irqs < 4) {
			printf("piano-gic: irq timer %llu\n", piano_gic_irqs);
		}
		rtclock_intr(FALSE);
	} else if (id < 1020u) {
		piano_gic_other++;
		if (piano_gic_other < 8) {
			printf("piano-gic: irq id %u\n", id);
		}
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
	uint64_t mpidr, sre, icc_ctlr, aff;
	uint32_t typer_lo, typer_hi, waker, ctlr, i, frames = PIANO_GICR_FRAMES;
	uint32_t frame = PIANO_GICR_FRAMES;
	uint32_t bit = 1u << (PIANO_TIMER_INTID - 16u);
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
		printf("piano-gic: mapping failed gicd=%p gicr=%p\n", gicd, gicr);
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
	printf("piano-gic: ctlr 0x%x icc_ctlr 0x%llx sre 0x%llx ds %d mode %s mpidr 0x%llx\n",
	    ctlr, icc_ctlr, sre, ds, irq_mode ? "irq" : "fiq", mpidr);

	if (!dist_done) {
		uint32_t want = ctlr | PIANO_GICD_ARE_NS |
		    (irq_mode ? PIANO_GICD_ENGRP1NS : PIANO_GICD_ENGRP0);
		*(volatile uint32_t *)(gicd + PIANO_GICD_CTLR) = want;
		__builtin_arm_isb(ISB_SY);
		dist_done = 1;
		printf("piano-gic: distributor ctlr 0x%x -> 0x%x\n", ctlr,
		    *(volatile uint32_t *)(gicd + PIANO_GICD_CTLR));
	}

	for (i = 0; i < frames; i++) {
		volatile uint8_t *f = gicr + (uint64_t)i * PIANO_GICR_STRIDE;
		typer_lo = *(volatile uint32_t *)(f + PIANO_GICR_TYPER);
		typer_hi = *(volatile uint32_t *)(f + PIANO_GICR_TYPER + 4);
		aff = ((uint64_t)typer_hi << 32) | typer_lo;
		if ((aff >> 32) == (mpidr & 0x00ffffffULL) &&
		    ((aff >> 56) & 0xff) == ((mpidr >> 32) & 0xff)) {
			frame = i;
			break;
		}
		if (typer_lo & (1u << 4)) {	/* GICR_TYPER.Last */
			break;
		}
	}
	if (frame == PIANO_GICR_FRAMES) {
		printf("piano-gic: no redistributor for mpidr 0x%llx\n", mpidr);
		return;
	}
	rd = gicr + (uint64_t)frame * PIANO_GICR_STRIDE;

	waker = *(volatile uint32_t *)(rd + PIANO_GICR_WAKER);
	if (waker & 2u) {
		*(volatile uint32_t *)(rd + PIANO_GICR_WAKER) = waker & ~1u;
		for (i = 0; i < 1000000u; i++) {
			if ((*(volatile uint32_t *)(rd + PIANO_GICR_WAKER) & 2u) == 0) {
				break;
			}
		}
	}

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
		__builtin_arm_wsr64("S3_0_C12_C12_7", 1); /* ICC_IGRPEN1_EL1 */
		ml_install_interrupt_handler(NULL, 0, NULL,
		    (IOInterruptHandler)piano_gic_irq_handler, NULL);
	} else {
		__builtin_arm_wsr64("S3_0_C12_C8_3", 0);  /* ICC_BPR0_EL1 */
		__builtin_arm_wsr64("S3_0_C12_C12_6", 1); /* ICC_IGRPEN0_EL1 */
	}
	__builtin_arm_isb(ISB_SY);

	printf("piano-gic: cpu mpidr 0x%llx frame %u waker 0x%x igrpen0 0x%llx igrpen1 0x%llx\n",
	    mpidr, frame, *(volatile uint32_t *)(rd + PIANO_GICR_WAKER),
	    __builtin_arm_rsr64("S3_0_C12_C12_6"),
	    __builtin_arm_rsr64("S3_0_C12_C12_7"));
}