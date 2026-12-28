#!/bin/bash
# Emulate the My Cloud Home far enough to test U-Boot, Linux and the installer: QEMU's ZynqMP
# board (4 Cortex-A53) with a small monitor (mon.c) that answers the RTD1295 registers, and
# WD's real 64-bit second-stage U-Boot.  Needs test/emulator/prepare-stock.sh first.
#   K=kernel-address file (default: our U-Boot), D=device tree, I=rootfs-address file
#   USB=stick image, SATA=disk image, BTN=1 reset button held, T=timeout in seconds
#   test/emulator/run.sh
set -euo pipefail
. "$(dirname "$0")/../../scripts/common.sh"
cd "$TOP"
[ -s test/emulator/stock/u-boot64-el1.bin ] || die "run test/emulator/prepare-stock.sh first"
U=$(ls -d work/build/u-boot-*/ 2>/dev/null | sort -V | tail -1)
L=$(ls -d work/build/linux-*/ 2>/dev/null | sort -V | tail -1)
U=${U%/}; L=${L%/}
K=${K:-$U/u-boot.bin}
D=${D:-$L/arch/arm64/boot/dts/realtek/rtd1295-wd-monarch.dtb}
I=${I:-test/emulator/stock/env.bin}
l() { printf ' -device loader,file=/w/%s,addr=%s,force-raw=on' "$1" "$2"; }
LOAD="$(l test/emulator/stock/u-boot64-el1.bin 0x21000; l test/emulator/stock/env.bin 0x10000000; l "$K" 0x03000000; l "$D" 0x01F00000; l "$I" 0x02200000)"
[ -n "${USB:-}" ] && LOAD+=" -drive if=none,id=u,file=/w/$USB,format=raw,cache=unsafe -device usb-storage,drive=u,bus=usb-bus.0"
[ -n "${SATA:-}" ] && LOAD+=" -drive if=none,id=s,file=/w/$SATA,format=raw,cache=unsafe -device ide-hd,drive=s,bus=ide.0"
docker run --rm -i -u "$(id -u):$(id -g)" -v "$TOP:/w" -w /w/test/emulator "$IMAGE" bash -c '
	set -e
	aarch64-linux-gnu-gcc -O1 -Wall -nostdlib -static -ffreestanding -mgeneral-regs-only -mstrict-align \
		-mno-outline-atomics -fno-pic -no-pie -Wl,-T,mon.lds,--build-id=none -o /tmp/mon.elf start.S mon.c
	python3 -c "import struct,sys; open(\"/tmp/cfg.bin\",\"wb\").write(struct.pack(\"<3I\",0x21000,int(sys.argv[1]),2))" "${1:-0}"
	exec timeout "$2" qemu-system-aarch64 -M xlnx-zcu102,secure=on,virtualization=on -m 2G -smp 4 \
		-nographic -nic none -semihosting -audio none \
		-device loader,file=/tmp/mon.elf,cpu-num=0 -device loader,file=/tmp/cfg.bin,addr=0x6ffff000,force-raw=on $3' \
	run "${BTN:-0}" "${T:-120}" "$LOAD"
