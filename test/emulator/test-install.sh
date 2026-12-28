#!/bin/bash
# Emulator test of the stick image and the disk installer (logs in work/test-*.log):
#  1. the installer stick (button held) with an empty 40 GB SATA disk: install, power off
#  2. start from the SATA disk as WD's boot loader would (the images its firmware table lists)
set -euo pipefail
. "$(dirname "$0")/../../scripts/common.sh"
cd "$TOP"
[ -s out/wd-monarch-usb.img ] || die "run ./make-image.sh first"
FWT=packaging/wd-monarch-tools/usr/lib/wd-monarch/wdfwtable.py
cp --reflink=auto out/wd-monarch-usb.img work/test-stick.img
echo test > work/install-to-disk
in_docker mcopy -o -i work/test-stick.img@@1M work/install-to-disk ::install-to-disk
rm -f work/test-sata.img; truncate -s 40G work/test-sata.img
log "1: installer (log work/test-install.log)"
T=${T1:-900} BTN=1 USB=work/test-stick.img SATA=work/test-sata.img test/emulator/run.sh </dev/null > work/test-install.log 2>&1 || true
grep -a -o 'wd-install: [A-Za-z].*\|wd-update-uboot: .*\|reboot: Power down' work/test-install.log | cut -c1-150
log "disk"
python3 "$FWT" check work/test-sata.img
rm -rf work/test-fw; python3 "$FWT" extract work/test-sata.img B work/test-fw
log "2: start from the disk (log work/test-disk.log)"
T=${T2:-240} K=work/test-fw/kernel D=work/test-fw/dtb I=work/test-fw/rootfs SATA=work/test-sata.img \
	test/emulator/run.sh </dev/null > work/test-disk.log 2>&1 || true
grep -aE 'bootflow|Retrieving|Kernel command line|Linux version|EXT4-fs .*mounted|swap on|login:|FAILED' work/test-disk.log | cut -c1-150
grep -aq 'mycloud login:' work/test-disk.log && log "PASS: the installed disk starts" || die "the installed disk did not reach the login prompt"
