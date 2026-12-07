// SPDX-License-Identifier: BSD-2-Clause-Patent
/* OpenArmBoot parity: our pre-UEFI boot-flag codec (firmware/selector/bootflag.h) against the published
 * OpenArmBoot v1.0 codec (Spec 02 Profile A, include/openarmboot/bootflag.h of the pinned pin "openarmboot").
 * The two headers are independent code with the same wire contract; this test is what turns "we follow the spec"
 * from a claim into a check: same byte in, same answer out, for every byte and every writer request, and the same
 * selector decision for every input combination.
 *
 * Run it on the build host with the pin materialised (python3 scripts/fetch-pins.py --only openarmboot):
 *   make -C firmware/selector parity            (OA_ROOT defaults to ../../unixnu-research/openarmboot)
 * It does not run in `make test`: the pin is a fetched checkout, and a selector build must not need the network.
 */
#include <stdio.h>

#include "../bootflag.h"
#include "openarmboot/bootflag.h"

static int checks;
static int fails;

#define CHECK(c, ...) do { checks++; if (!(c)) { fails++; if (fails <= 20) { printf("FAIL %s:%d: ", __FILE__, __LINE__); printf(__VA_ARGS__); printf("\n"); } } } while (0)

/* The two target enums are the same five values in the same order; state it once so a reorder on either side is caught. */
static void test_target_values(void)
{
	CHECK((int)PIANO_TARGET_STOCK == (int)OAB_TARGET_STOCK && (int)PIANO_TARGET_ANDROID == (int)OAB_TARGET_ANDROID &&
	      (int)PIANO_TARGET_MACOS == (int)OAB_TARGET_MACOS && (int)PIANO_TARGET_FASTBOOT == (int)OAB_TARGET_FASTBOOT &&
	      (int)PIANO_TARGET_UBUNTU == (int)OAB_TARGET_UBUNTU, "the target enums moved apart");
	CHECK((int)PIANO_REQ_ONCE_ANDROID == (int)OAB_REQ_ONCE_ANDROID && (int)PIANO_REQ_ONCE_MACOS == (int)OAB_REQ_ONCE_MACOS &&
	      (int)PIANO_REQ_ONCE_CLEAR == (int)OAB_REQ_ONCE_CLEAR && (int)PIANO_REQ_DEFAULT_ANDROID == (int)OAB_REQ_DEFAULT_ANDROID &&
	      (int)PIANO_REQ_DEFAULT_MACOS == (int)OAB_REQ_DEFAULT_MACOS && (int)PIANO_REQ_RESET == (int)OAB_REQ_RESET &&
	      (int)PIANO_REQ_ONCE_UBUNTU == (int)OAB_REQ_ONCE_UBUNTU && (int)PIANO_REQ_DEFAULT_UBUNTU == (int)OAB_REQ_DEFAULT_UBUNTU &&
	      (int)PIANO_REQ_ONCE_WINDOWS == (int)OAB_REQ_ONCE_WINDOWS && (int)PIANO_REQ_DEFAULT_WINDOWS == (int)OAB_REQ_DEFAULT_WINDOWS &&
	      (int)PIANO_REQ_LAST == (int)OAB_REQ_LAST, "the writer request numbers moved apart");
	CHECK(PIANO_BOOTFLAG_PPID == OAB_BOOTFLAG_DEFAULT_PPID && PIANO_BOOTFLAG_OFFSET == OAB_BOOTFLAG_DEFAULT_OFFSET,
	      "the SDAM cell (PPID 0x071, offset 0x49) moved apart");
}

/* Every byte: ownership, decode, and every writer request; every pair: the stored form. */
static void test_byte_codec(void)
{
	for (unsigned v = 0; v <= 0xFFu; v++) {
		int ours = piano_bootflag_ours(v);
		int upstream = oab_bootflag_ours(v);
		unsigned o1 = 0x5A, d1 = 0x5A, o2 = 0x5A, d2 = 0x5A;
		int r1 = piano_bootflag_decode(v, &o1, &d1);
		int r2 = oab_bootflag_decode(v, &o2, &d2);

		CHECK(ours == upstream, "ours(%#x) = %d, upstream %d", v, ours, upstream);
		CHECK(r1 == r2, "decode(%#x) rc %d, upstream %d", v, r1, r2);
		if (r1 == 0 && r2 == 0) {
			CHECK(o1 == o2 && d1 == d2, "decode(%#x) = (%u,%u), upstream (%u,%u)", v, o1, d1, o2, d2);
			CHECK(piano_bootflag_encode(o1, d1) == oab_bootflag_encode(o2, d2), "encode of %#x's fields", v);
		}
		for (int req = OAB_REQ_ONCE_ANDROID; req <= OAB_REQ_LAST; req++) {
			unsigned n1 = 0x5A, n2 = 0x5A;
			int a1 = piano_bootflag_apply(v, req, &n1);
			int a2 = oab_bootflag_apply(v, req, &n2);

			CHECK(a1 == a2, "apply(%#x, %d) rc %d, upstream %d", v, req, a1, a2);
			if (a1 == 0 && a2 == 0) {
				CHECK(n1 == n2, "apply(%#x, %d) = %#x, upstream %#x", v, req, n1, n2);
			}
		}
	}
	for (unsigned once = 0; once <= 3u; once++) {
		for (unsigned def = 0; def <= 3u; def++) {
			CHECK(piano_bootflag_encode(once, def) == oab_bootflag_encode(once, def),
			      "encode(%u,%u) differs", once, def);
		}
	}
}

/* The pre-OS decision: the same six inputs and the same byte must give the same target, the same consume, the
 * same new byte and the same fallback. 64 input combinations x the bytes that matter. */
static const unsigned k_flag_samples[] = {
	0x00, 0x01, 0x02, 0x03, 0xA0, 0xA1, 0xA2, 0xA3, 0xA4, 0xA5, 0xA6, 0xA7, 0xA8,
	0xE0, 0xE1, 0xE2, 0xE3, 0xE4, 0xE5, 0xE6, 0xE7, 0xE8, 0xE9, 0xEA, 0xEB, 0xEC, 0xED, 0xEE, 0xEF,
	0xB0, 0xC4, 0xF0, 0xF3, 0xFF
};

static void test_selector(void)
{
	for (unsigned bits = 0; bits < 64u; bits++) {
		struct piano_sel_in in1;
		struct oab_sel_in in2;

		in1.can_run = in2.can_run = 1;
		in1.bootmode_stock = in2.bootmode_stock = (bits >> 0) & 1u;
		in1.have_uefi = in2.have_uefi = (bits >> 1) & 1u;
		in1.key_down = in2.key_down = (bits >> 2) & 1u;
		in1.key_up = in2.key_up = (bits >> 3) & 1u;
		in1.flag_ok = in2.flag_ok = (bits >> 4) & 1u;
		for (unsigned s = 0; s < sizeof(k_flag_samples) / sizeof(k_flag_samples[0]); s++) {
			in1.flag = in2.flag = k_flag_samples[s];
			in1.can_run = (bits >> 5) & 1u;
			in2.can_run = in1.can_run;
			struct piano_sel_out o1 = piano_select(&in1);
			struct oab_sel_out o2 = oab_select(&in2);

			CHECK((int)o1.target == (int)o2.target, "select(bits %u, flag %#x) target %d, upstream %d",
			      bits, in1.flag, (int)o1.target, (int)o2.target);
			CHECK(o1.write_flag == o2.write_flag, "select(bits %u, flag %#x) write_flag %d, upstream %d",
			      bits, in1.flag, o1.write_flag, o2.write_flag);
			if (o1.write_flag && o2.write_flag) {
				CHECK(o1.new_flag == o2.new_flag, "select(bits %u, flag %#x) new byte %#x, upstream %#x",
				      bits, in1.flag, o1.new_flag, o2.new_flag);
			}
			CHECK((int)o1.if_write_fails == (int)o2.if_write_fails,
			      "select(bits %u, flag %#x) fallback %d, upstream %d",
			      bits, in1.flag, (int)o1.if_write_fails, (int)o2.if_write_fails);
		}
	}
}

int main(void)
{
	test_target_values();
	test_byte_codec();
	test_selector();
	printf("openarmboot parity: %d checks, %d failures\n", checks, fails);
	return fails ? 1 : 0;
}
