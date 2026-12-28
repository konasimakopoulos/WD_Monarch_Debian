#!/bin/bash
# Make the files from WD's firmware that the emulator needs, in test/emulator/stock/ (not in git).
#   test/emulator/prepare-stock.sh PATH/TO/WD-GPL-UBOOT-SOURCE
# The 64-bit second stage U-Boot ships only as a binary in WD's GPL source package for the
# My Cloud Home: uboot/examples/flash_writer_u/bootimage/u-boot64.bin.
set -euo pipefail
cd "$(dirname "$0")"
SRC=${1:?usage: prepare-stock.sh WD_GPL_UBOOT_DIR}
mkdir -p stock
B=$(find "$SRC" -path '*flash_writer_u/bootimage/u-boot64.bin' | head -1)
[ -n "$B" ] || { echo "u-boot64.bin not found in $SRC" >&2; exit 1; }
echo "b07fb8f6faacfb258956b965716ff45902ac80e465e7e436fc9640fbf07bd0d7  $B" | sha256sum -c --quiet - ||
	echo "WARNING: this u-boot64.bin is not the one the emulator was tested with" >&2
# QEMU starts it at EL1, the box at EL2: skip the one call that sets up EL2 (at 0x210bc).
python3 - "$B" stock/u-boot64-el1.bin <<'X'
import struct, sys
d = bytearray(open(sys.argv[1], "rb").read())
assert struct.unpack_from("<I", d, 0xbc)[0] == 0x9400001c, "unexpected code at 0x210bc"
struct.pack_into("<I", d, 0xbc, 0xd503201f)	# nop
open(sys.argv[2], "wb").write(d)
X
# the environment that the 32-bit first stage leaves at 0x10000000 (test values)
python3 mkenv.py stock/env.bin bootcmd=bootr kernel_loadaddr=0x03000000 fdt_loadaddr=0x01F00000 \
	rootfs_loadaddr=0x02200000 ethaddr=00:14:ee:01:02:03 serial=WXTEST123 bootdelay=0
echo "made test/emulator/stock/u-boot64-el1.bin and env.bin"
