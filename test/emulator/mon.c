// Test monitor: makes the QEMU machine xlnx-zcu102 (4 Cortex-A53, RAM at 0, AHCI,
// DWC3) look like a My Cloud Home.  It runs in EL2, and the code under test in EL1
// (on the device it is EL2).  Accesses to the RTD1295 registers fault in stage 2 of
// the address translation, and are emulated here.
typedef unsigned char u8; typedef unsigned short u16; typedef unsigned int u32; typedef unsigned long u64;
#define R(a) (*(volatile u32 *)(u64)(a))
#define sr(r) ({ u64 v; asm volatile("mrs %0, " #r : "=r"(v)); v; })
#define sw(r, v) asm volatile("msr " #r ", %0" :: "r"((u64)(v)))
void enter(u64 pc, u64 spsr);

#define STORE	0x70000000UL		/* copy of 0x98000000 - 0x98200000 */
#define UART	0xff000000UL		/* Cadence UART 0 */
#define CFG	0x6ffff000UL		/* [0] entry, [1] 1 = button held, [2] EL of CPU 0 */
static volatile u64 pt[4] __attribute__((aligned(4096)));
static volatile u32 lock;

static void lk(void) { while (__atomic_exchange_n(&lock, 1, __ATOMIC_ACQUIRE)) ; }
static void ul(void) { __atomic_store_n(&lock, 0, __ATOMIC_RELEASE); }
static void pc(char c) { while (R(UART + 0x2c) & 0x10) ; R(UART + 0x30) = c; }
static void ps(const char *s) { while (*s) pc(*s++); }
static void px(u64 v) { for (int i = 60; i >= 0; i -= 4) if (v >> i || !i) pc("0123456789abcdef"[(v >> i) & 15]); }
static void die(const char *s) { ps("\n[mon] "); ps(s); pc('\n');
	asm volatile("mov x0, #0x18\n mov x1, #0\n hlt #0xf000" ::: "x0", "x1"); for (;;) ; }
static void logw(const char *s, u64 a, u64 v) { ps("\n[mon] "); ps(s); pc(' '); px(a); pc(' '); px(v); pc('\n'); }

static void setup_cpu(void)
{
	pt[0] = 0x7fd;			/* stage 2: only the first GiB is there */
	sw(vttbr_el2, pt); sw(vtcr_el2, 0x80003560);
	asm volatile("dsb sy; tlbi alle1; dsb sy; isb");
	sw(hcr_el2, 1UL << 31 | 1);	/* EL1 is 64-bit, stage 2 is on */
	sw(cptr_el2, 0x33ff); sw(cnthctl_el2, 3); sw(cntvoff_el2, 0);
	sw(vmpidr_el2, sr(mpidr_el1)); sw(vpidr_el2, sr(midr_el1));
	sw(sctlr_el1, 0x30d00800); sw(sp_el1, 0x0f000000 + (sr(mpidr_el1) & 3) * 0x1000);
	asm volatile("isb");
}

void mon_main(void)
{
	u64 cpu = sr(mpidr_el1) & 3;

	if (!cpu) {
		R(UART) = 0x14; R(UART + 4) = 0x20;
		for (u64 a = STORE; a < STORE + 0x200000; a += 8) *(volatile u64 *)a = 0;
		R(STORE + 0x1a204) = 0x00020000;			/* chip revision B00 */
		asm volatile("dsb sy");
		for (int i = 1; i < 4; i++) { R(0xfd5c0040 + 8 * i) = (u32)(u64)0x6f000000; R(0xfd5c0044 + 8 * i) = 0; }
		R(0xfd5c0020) |= 0xf;
		R(0xfd1a0104) &= ~0x3c0eu;
	}
	setup_cpu();
	if (cpu) {		/* as the boot ROM: wait in EL3 */
		u32 e;
		while (!(e = R(STORE + 0x1aa44))) asm volatile("wfe");
		lk(); logw("CPU released to", cpu, e); ul();
		enter(e, 0x3c5);
	}
	ps("[mon] start\n");
	enter(R(CFG), 0x3c5);
}

#define USB	0xfe200000UL
#define AHCI	0xfd0c0000UL

static u32 rd(u64 pa, int sz)
{
	u32 o = pa - 0x98000000, v;

	if (o >= 0x7800 && o < 0x7820) {	/* 8250 */
		switch ((o - 0x7800) >> 2) {
		case 0: if (R(STORE + 0x780c) & 0x80) return R(STORE + 0x7820);
			return R(UART + 0x2c) & 2 ? 0 : R(UART + 0x30);
		case 1: return R(STORE + 0x7804);
		case 2: {	/* transmitter empty interrupt: pending until it is read */
			u32 f = R(STORE + 0x7828) ? 0xc0 : 0;
			if (R(STORE + 0x7824)) { R(STORE + 0x7824) = 0; return f | 2; }
			return f | 1; }
		case 5: return 0x60 | !(R(UART + 0x2c) & 2);
		case 6: v = R(STORE + 0x7810);	/* loopback test of the Linux driver */
			return v & 0x10 ? (v & 1) << 5 | (v & 2) << 3 | (v & 0xc) << 4 : 0xb0;
		case 7: return R(STORE + 0x781c);
		}
	}
	if (o >= 0x20000 && o < 0x28100) return R(USB + o - 0x20000);
	if (o >= 0x28100 && o < 0x29000 && (o < 0x28280 || o >= 0x28300)) return R(USB + 0xc000 + o - 0x28000);
	if (o >= 0x3f000 && o < 0x3ff00) return R(AHCI + o - 0x3f000);
	if (o == 0x1b50c) return (u32)(sr(cntpct_el0) * 27 * 2 / 125);	/* 27 MHz timer of the stock firmware */
	v = *(volatile u32 *)(STORE + (o & ~3u));
	if (o == 0x1a000) v = 1;	/* hardware semaphore is free */
	if (o >> 2 == 0x7120 >> 2) v = R(CFG + 4) ? 0 : 4;	/* iso GPIO 34, low = pressed */
	return v >> ((o & 3) * 8);
}

static void uart_irq(void)
{
	if (!(R(STORE + 0x7804) & 2)) return;
	R(STORE + 0x7824) = 1; R(STORE + 0x7000) |= 4;		/* UART0 in the ISO interrupt controller */
	R(0xf9010200 + 73 / 32 * 4) = 1u << 73 % 32;		/* SPI 41 */
}

static void wr(u64 pa, int sz, u64 v)
{
	u32 o = pa - 0x98000000, m, s = (o & 3) * 8;

	if (o >= 0x7800 && o < 0x7820) {
		if (o == 0x7800 && R(STORE + 0x780c) & 0x80) { R(STORE + 0x7820) = v; return; }
		if (o == 0x7800) { pc(v); uart_irq(); return; }
		if (o == 0x7804) { R(STORE + o) = v; if (!(R(STORE + 0x780c) & 0x80)) uart_irq(); return; }
		if (o == 0x7808) { R(STORE + 0x7828) = v & 1; return; }
	}
	if (o >= 0x20000 && o < 0x28100) {
		R(USB + o - 0x20000) = v;
		/* QEMU wants the high half of ERSTBA last, but DWC3 and so Linux has it first. */
		if (o == 0x21030) R(USB + 0x1034) = R(USB + 0x1034);
		return;
	}
	if (o >= 0x28100 && o < 0x29000 && (o < 0x28280 || o >= 0x28300)) { R(USB + 0xc000 + o - 0x28000) = v; return; }
	if (o >= 0x3f000 && o < 0x3ff00) { R(AHCI + o - 0x3f000) = v; return; }
	if (o == 0x7000) { if (!(v & 1)) R(STORE + o) &= ~v; return; }
	if (o == 0x16037) v &= ~0x10;	/* reset of the Ethernet MAC is done at once */
	if (o == 0x7680 && (v & 0xff) == 0xff) die("watchdog reset");
	if (o == 0x13210) v &= ~0x80;	/* USB3 PHY bus is never busy */
	m = sz == 1 ? 0xff : sz == 2 ? 0xffff : ~0u;
	R(STORE + (o & ~3u)) = (R(STORE + (o & ~3u)) & ~(m << s)) | ((v & m) << s);
	if (o == 0x1aa44) asm volatile("dsb sy; sev");
	if (o == 0x28280) R(STORE + o) = v & ~(1u << 23);
}

/* GIC: the same IP at another address.  SPI 28 (SATA) is SPI 133, SPI 21 (USB) is SPI 65. */
static const u16 map[][2] = { { 60, 165 }, { 53, 97 } };
static u32 gic_rd(u64 pa)
{
	if (pa < 0xff012000) return R(0xf9010000 + pa - 0xff011000);
	u32 v = R(0xf9020000 + pa - 0xff012000);
	if (pa == 0xff01200c) for (int i = 0; i < 2; i++) if ((v & 0x3ff) == map[i][1]) v = map[i][0];
	return v;
}
static void gic_wr(u64 pa, u32 v)
{
	u32 o = pa - 0xff011000;
	if (o < 0x1000) {
		if (o >= 0x100 && o < 0x400 && v != ~0u)
			for (int i = 0; i < 2; i++)
				if ((o & 0x7f) / 4 == map[i][0] / 32 && v & (1u << map[i][0] % 32)) {
					R(0xf9010000 + (o & ~0x7f) + map[i][1] / 32 * 4) = 1u << map[i][1] % 32;
					v &= ~(1u << map[i][0] % 32);
				}
		R(0xf9010000 + o) = v;
		return;
	}
	if (pa == 0xff012010) for (int i = 0; i < 2; i++) if ((v & 0x3ff) == map[i][0]) v = map[i][1];
	R(0xf9020000 + o - 0x1000) = v;
}

static u64 xlat(u64 va)
{
	asm volatile("at s1e1r, %0; isb" :: "r"(va));
	u64 p = sr(par_el1);
	return p & 1 ? ~0UL : (p & 0xfffffffff000UL) | (va & 0xfff);
}

static u64 load(u64 pa, int sz)
{
	if (pa >= 0xff011000 && pa < 0xff018000) return (gic_rd(pa & ~3UL) >> (pa & 3) * 8) & (sz == 1 ? 0xff : sz == 2 ? 0xffff : ~0u);
	if (pa < 0x98000000 || pa >= 0x98200000) { logw("read of unknown address", pa, sr(elr_el2)); return 0; }
	if (sz == 8) return rd(pa, 4) | (u64)rd(pa + 4, 4) << 32;
	return rd(pa, sz) & (sz == 1 ? 0xff : sz == 2 ? 0xffff : ~0u);
}
static void store(u64 pa, int sz, u64 v)
{
	if (pa >= 0xff011000 && pa < 0xff018000) {
		if (sz < 4) {
			u32 m = (sz == 1 ? 0xff : 0xffff) << (pa & 3) * 8;
			v = (gic_rd(pa & ~3UL) & ~m) | ((u32)v << (pa & 3) * 8 & m);
		}
		gic_wr(pa & ~3UL, v); return;
	}
	if (pa < 0x98000000 || pa >= 0x98200000) { logw("write to unknown address", pa, sr(elr_el2)); return; }
	if (sz == 8) { wr(pa, 4, (u32)v); wr(pa + 4, 4, v >> 32); } else wr(pa, sz, v);
}

void trap(u64 vec, u64 *x)
{
	u64 esr = sr(esr_el2), far = sr(far_el2), elr = sr(elr_el2), spsr = sr(spsr_el2);
	u32 ec = esr >> 26;

	if (ec == 0x25) lock = 0;	/* a fault in the monitor itself */
	lk();
	if ((ec != 0x24) || (esr & 0x3c) != 0x04) {
		logw("unexpected exception: ESR, ELR", esr, elr); logw("FAR, SPSR", far, spsr);
		logw("LR, vector", x[30], vec); die("stop");
	}
	u64 ipa = xlat(elr), pa = (sr(hpfar_el2) & ~0xfUL) << 8 | (far & 0xfff);
	if (ipa == ~0UL || pa == ~0UL) { logw("no translation: ELR, FAR", elr, far); die("stop"); }
	u32 in = R(ipa);
	int sz = 1 << (in >> 30), rt = in & 31, rn = (in >> 5) & 31, opc = (in >> 22) & 3;
	if ((in & 0x3f000000) == 0x39000000 || (in & 0x3f000000) == 0x38000000) {
		if (!(in & 0x01000000) && !(in & 0x00200000) && (in & 0x400)) {	/* pre or post index */
			long imm = (long)((u64)in << 43) >> 55;
			if (rn == 31) die("SP writeback");
			x[rn] += imm;
		}
		if (opc == 0) store(pa, sz, rt == 31 ? 0 : x[rt]);
		else {
			u64 v = load(pa, sz);
			if (opc > 1) { int b = 64 - 8 * sz; v = (long)(v << b) >> b; if (opc == 3) v = (u32)v; }
			if (rt != 31) x[rt] = v;
		}
	} else if ((in & 0x3fe00000) == 0x08800000 || (in & 0x3fe00000) == 0x08c00000) {	/* stlr, ldar */
		if (in & 0x00400000) { u64 v = load(pa, sz); if (rt != 31) x[rt] = v; }
		else store(pa, sz, rt == 31 ? 0 : x[rt]);
	} else { logw("cannot decode: ELR, instruction", elr, in); logw("PA", pa, 0); die("stop"); }
	ul();
	sw(elr_el2, elr + 4);
	sw(spsr_el2, spsr);
}
