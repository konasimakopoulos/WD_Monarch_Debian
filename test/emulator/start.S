// Entry and vectors of the test monitor, see mon.c
.section .text.start,"ax"
.global _start
_start:
	// EL3: make all interrupts non-secure, then go to EL2
	mrs	x0, mpidr_el1
	and	x0, x0, #3
	mov	w5, #-1
	ldr	x1, =0xf9010080
	mov	x2, #6
	cbz	x0, 1f
	mov	x2, #1
1:	str	w5, [x1], #4
	subs	x2, x2, #1
	b.ne	1b
	ldr	x1, =0xf9020000
	mov	w2, #0xff
	str	w2, [x1, #4]
	mov	w2, #3
	str	w2, [x1]
	cbnz	x0, 2f
	ldr	x1, =0xf9010000
	str	w2, [x1]
2:	ldr	x1, =62500000
	msr	cntfrq_el0, x1
	msr	cptr_el3, xzr
	mov	x1, #0x5b1
	msr	scr_el3, x1
	ldr	x1, =0x30c50830
	msr	sctlr_el2, x1
	mov	x1, #0x3c9
	msr	spsr_el3, x1
	adr	x1, el2
	msr	elr_el3, x1
	isb
	eret
el2:
	mrs	x0, mpidr_el1
	and	x0, x0, #3
	ldr	x1, =stacks_end
	sub	x1, x1, x0, lsl #14
	mov	sp, x1
	ldr	x1, =vectors
	msr	vbar_el2, x1
	isb
	bl	mon_main
1:	wfe
	b	1b

// void enter(u64 pc, u64 spsr)
.global enter
enter:
	msr	elr_el2, x0
	msr	spsr_el2, x1
	mov	x0, xzr
	mov	x1, xzr
	mov	x2, xzr
	mov	x3, xzr
	isb
	eret

.align 11
.global vectors
vectors:
.rept 16
	.align 7
	sub	sp, sp, #272
	stp	x0, x1, [sp]
	adr	x0, .
	b	common
.endr
.align 7
common:
	stp	x2, x3, [sp, #16]
	stp	x4, x5, [sp, #32]
	stp	x6, x7, [sp, #48]
	stp	x8, x9, [sp, #64]
	stp	x10, x11, [sp, #80]
	stp	x12, x13, [sp, #96]
	stp	x14, x15, [sp, #112]
	stp	x16, x17, [sp, #128]
	stp	x18, x19, [sp, #144]
	stp	x20, x21, [sp, #160]
	stp	x22, x23, [sp, #176]
	stp	x24, x25, [sp, #192]
	stp	x26, x27, [sp, #208]
	stp	x28, x29, [sp, #224]
	str	x30, [sp, #240]
	mov	x1, sp
	bl	trap
	ldp	x2, x3, [sp, #16]
	ldp	x4, x5, [sp, #32]
	ldp	x6, x7, [sp, #48]
	ldp	x8, x9, [sp, #64]
	ldp	x10, x11, [sp, #80]
	ldp	x12, x13, [sp, #96]
	ldp	x14, x15, [sp, #112]
	ldp	x16, x17, [sp, #128]
	ldp	x18, x19, [sp, #144]
	ldp	x20, x21, [sp, #160]
	ldp	x22, x23, [sp, #176]
	ldp	x24, x25, [sp, #192]
	ldp	x26, x27, [sp, #208]
	ldp	x28, x29, [sp, #224]
	ldr	x30, [sp, #240]
	ldp	x0, x1, [sp]
	add	sp, sp, #272
	eret
.bss
.align 12
	.skip 4 << 14
stacks_end:
