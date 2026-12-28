#!/bin/bash
# In the build container: make wd-monarch-tools from packaging/wd-monarch-tools.
set -euo pipefail
TOP=/w; . /w/scripts/common.sh
V=$(cat "$TOP/VERSION"); PKG=wd-monarch-tools
D=$(mktemp -d)
cp -a "$TOP/packaging/$PKG/." "$D/"
mkdir -p "$D/DEBIAN" "$D/usr/share/doc/$PKG"
cp "$TOP/LICENSE" "$D/usr/share/doc/$PKG/copyright"
chmod -R u=rwX,go=rX "$D"
chmod 755 "$D"/usr/sbin/* "$D"/etc/kernel/*/* "$D/usr/lib/wd-monarch/wdfwtable.py"
cat > "$D/DEBIAN/control" <<X
Package: $PKG
Version: $V
Architecture: all
Maintainer: $MAINT
Depends: python3-minimal, device-tree-compiler, fdisk, e2fsprogs, util-linux, dosfstools, tar
Section: admin
Priority: optional
Description: Boot and install tools for Debian on the WD My Cloud Home
 wd-update-boot writes the kernels and extlinux.conf that U-Boot reads (run by the kernel
 hooks).  wd-update-uboot writes U-Boot and WD's firmware table to the internal disk.
 wd-install-disk installs the running system from a USB stick to the internal disk.
X
echo /etc/default/wd-monarch > "$D/DEBIAN/conffiles"
rm -f "$OUT"/debs/${PKG}_*.deb
dpkg-deb --root-owner-group -Zxz -b "$D" "$OUT/debs/${PKG}_${V}_all.deb" >/dev/null
rm -rf "$D"
log "$PKG $V done"
