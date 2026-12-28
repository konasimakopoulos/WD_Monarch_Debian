#!/bin/bash
# Test the apt repository and the packages in an arm64 chroot (qemu-user), with the system of
# out/wd-monarch-usb.img: signed index accepted, install, upgrade to a newer wd-monarch-tools,
# the kernel hook, and wd-update-uboot on a disk image (two slots).
set -euo pipefail
. "$(dirname "$0")/../scripts/common.sh"
if [ "${1:-}" != in-container ]; then
	[ -s "$OUT/wd-monarch-usb.img" ] || die "run ./make-image.sh first"
	[ -s "$TOP/repo/public/dists/stable/InRelease" ] || die "run repo/make-repo.sh first"
	# a second repository with a newer wd-monarch-tools, for the upgrade
	rm -rf "$WORK/test-debs" "$WORK/test-repo"; mkdir -p "$WORK/test-debs"
	cp "$OUT"/debs/*.deb "$WORK/test-debs/"
	in_docker bash -c 'set -e; cd /w/work/test-debs; f=$(ls wd-monarch-tools_*.deb); dpkg-deb -R $f t; rm $f
		sed -i "s/^Version: .*/&+test1/" t/DEBIAN/control; dpkg-deb --root-owner-group -b t wd-monarch-tools_test1_all.deb >/dev/null; rm -rf t'
	DEBS=/w/work/test-debs PUB=/w/work/test-repo "$TOP/repo/make-repo.sh" >/dev/null
	exec docker run --rm --cap-add SYS_ADMIN --security-opt seccomp=unconfined \
		--security-opt apparmor=unconfined --security-opt systempaths=unconfined \
		-v "$TOP:/w" "$IMAGE" bash /w/test/apt-test.sh in-container
fi
in_ns() {
	container=lxc unshare --user --map-users=0:0:65536 --map-groups=0:0:65536 --setuid 0 --setgid 0 \
		--mount --pid --fork --mount-proc bash -c '
		set -e
		mount -t binfmt_misc b /proc/sys/fs/binfmt_misc
		printf "%s" ":qemu-aarch64:M::\\x7fELF\\x02\\x01\\x01\\x00\\x00\\x00\\x00\\x00\\x00\\x00\\x00\\x00\\x02\\x00\\xb7\\x00:\\xff\\xff\\xff\\xff\\xff\\xff\\xff\\x00\\xff\\xff\\xff\\xff\\xff\\xff\\xff\\xff\\xfe\\xff\\xff\\xff:/usr/bin/qemu-aarch64-static:FPC" > /proc/sys/fs/binfmt_misc/register
		exec "$@"' in_ns "$@"
}
export LC_ALL=C.UTF-8
cat > /tmp/t.sh <<'X'
set -euo pipefail
R=/tmp/r; mkdir -p $R
ok() { echo "PASS: $*"; }
dd if=/w/out/wd-monarch-usb.img of=/tmp/root.img bs=512 skip=526336 status=none
debugfs -R "rdump / $R" /tmp/root.img 2>/dev/null
rm /tmp/root.img
mount -t proc p $R/proc; mount --rbind /dev $R/dev
c() { chroot $R "$@"; }
cp /w/repo/public/wd-monarch.asc $R/etc/apt/keyrings/ 2>/dev/null || { mkdir -p $R/etc/apt/keyrings; cp /w/repo/public/wd-monarch.asc $R/etc/apt/keyrings/; }
mkdir -p $R/srv/repo; mount --bind /w/repo/public $R/srv/repo
src() { printf 'Types: deb\nURIs: file:///srv/repo\nSuites: stable\nComponents: main\nArchitectures: arm64\nSigned-By: /etc/apt/keyrings/wd-monarch.asc\n' > $R/etc/apt/sources.list.d/wd-monarch.sources; }
src; mv $R/etc/apt/sources.list.d/debian.sources /tmp/ 2>/dev/null || true; : > $R/etc/apt/sources.list
c apt-get -qq update
c apt-cache policy linux-image-wd-monarch u-boot-wd-monarch wd-monarch-tools | grep -E '^[a-z]|Candidate'
ok "apt accepts the signed repository"
c apt-get -qq install -y --reinstall linux-image-wd-monarch u-boot-wd-monarch wd-monarch-tools >/dev/null
ok "install from the repository"
umount $R/srv/repo; mount --bind /w/work/test-repo $R/srv/repo
c apt-get -qq update; c apt-get -qq upgrade -y >/dev/null
v=$(c dpkg-query -Wf '${Version}' wd-monarch-tools); [[ $v == *+test1 ]] || { echo "FAIL upgrade: $v"; exit 1; }
ok "upgrade to wd-monarch-tools $v"

# kernel hook, as on the stick (boot partition at /boot/firmware)
mkdir -p $R/boot/firmware; mount -t tmpfs t $R/boot/firmware
c sh -c 'ROOT_PARTUUID=test-uuid /etc/kernel/postinst.d/zz-wd-update-boot'
grep -q 'root=PARTUUID=test-uuid' $R/boot/firmware/extlinux/extlinux.conf && ls $R/boot/firmware/vmlinuz-* >/dev/null
ok "kernel hook writes extlinux.conf and the kernel"
umount $R/boot/firmware

# wd-update-uboot on a disk image with the installer's layout
truncate -s 200M $R/tmp/d.img
printf 'label: gpt\nfirst-lba: 34\nstart=34, size=2014, type=8DA63339-0007-60C0-C436-083AC8230908, name=FW_TABLE\nstart=2048, size=64MiB, type=8DA63339-0007-60C0-C436-083AC8230908, name=WD_UBOOT\nsize=16MiB, name=boot, attrs=LegacyBIOSBootable\n' | sfdisk -q $R/tmp/d.img
off() { c python3 /usr/lib/wd-monarch/wdfwtable.py kernel-offset /tmp/d.img; }
c wd-update-uboot --disk /tmp/d.img; [ "$(off)" = 1048576 ]
c wd-update-uboot --disk /tmp/d.img | grep -q 'already has'
c wd-update-uboot --disk /tmp/d.img --force; [ "$(off)" = $((1048576 + 32 * 1048576)) ]
c wd-update-uboot --disk /tmp/d.img --force; [ "$(off)" = 1048576 ]
c python3 /usr/lib/wd-monarch/wdfwtable.py check /tmp/d.img | grep -c 'image OK' | grep -qx 9
cmp <(dd if=$R/tmp/d.img bs=1M skip=1 count=1 status=none | head -c $(stat -c %s $R/usr/lib/u-boot/wd_monarch/u-boot.bin)) $R/usr/lib/u-boot/wd_monarch/u-boot.bin
ok "wd-update-uboot: slot 0, unchanged, slot 1, slot 0, all 9 images OK"
echo "ALL PASSED"
X
in_ns bash /tmp/t.sh
