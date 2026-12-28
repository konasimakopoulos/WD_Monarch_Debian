#!/bin/bash
# In the build container: build work/u-boot-VERSION for the My Cloud Home, make the package.
set -euo pipefail
TOP=/w; . /w/scripts/common.sh
V=$1; SRC=$WORK/u-boot-$V; B=$WORK/build/u-boot-$V
export CROSS_COMPILE=aarch64-linux-gnu- SOURCE_DATE_EPOCH="$(git -C "$SRC" log -1 --format=%ct)"
log "build U-Boot $V"
mkdir -p "$B"
make -s -C "$SRC" O="$B" wd_monarch_defconfig
make -s -C "$SRC" O="$B" -j"$JOBS"
PKG=u-boot-wd-monarch; D=$(mktemp -d)
L=$D/usr/lib/u-boot/wd_monarch
mkdir -p "$D/DEBIAN" "$L" "$D/usr/share/doc/$PKG"
install -m 644 "$B/u-boot.bin" "$B/u-boot.dtb" "$L/"
install -m 644 "$B/.config" "$L/config"
cp "$SRC/Licenses/gpl-2.0.txt" "$D/usr/share/doc/$PKG/copyright"
cat > "$D/DEBIAN/control" <<X
Package: $PKG
Version: $V-$PKGREV
Architecture: arm64
Maintainer: $MAINT
Depends: wd-monarch-tools
Section: admin
Priority: optional
Description: U-Boot for the WD My Cloud Home (Monarch)
 WD's boot loader in the SPI flash starts this U-Boot in the place of a kernel, from the
 internal disk or, with the reset button held, from a USB stick.  It starts Debian with
 extlinux.  The package installs the files to /usr/lib/u-boot/wd_monarch.  Run
 "sudo wd-update-uboot" to write it to the internal disk (or set UBOOT_AUTO_UPDATE=yes in
 /etc/default/wd-monarch).  Nothing writes to the SPI flash or the eMMC.
X
cat > "$D/DEBIAN/postinst" <<'X'
#!/bin/sh
set -e
[ "$1" = configure ] || exit 0
UBOOT_AUTO_UPDATE=no
[ -r /etc/default/wd-monarch ] && . /etc/default/wd-monarch
# only on the internal disk made by wd-install-disk
D=$(lsblk -no PKNAME "$(findmnt -no SOURCE /)" 2>/dev/null || true)
[ -n "$D" ] && [ "$(lsblk -no PARTLABEL /dev/${D}1 2>/dev/null || true)" = FW_TABLE ] || exit 0
if [ "$UBOOT_AUTO_UPDATE" = yes ]; then
	wd-update-uboot || echo "u-boot-wd-monarch: wd-update-uboot failed, the old U-Boot stays" >&2
else
	echo "u-boot-wd-monarch: run \"sudo wd-update-uboot\" to write this U-Boot to the disk."
fi
X
chmod 755 "$D/DEBIAN/postinst"
rm -f "$OUT"/debs/${PKG}_*.deb
dpkg-deb --root-owner-group -Zxz -b "$D" "$OUT/debs/${PKG}_$V-${PKGREV}_arm64.deb" >/dev/null
rm -rf "$D"
log "U-Boot $V done"
