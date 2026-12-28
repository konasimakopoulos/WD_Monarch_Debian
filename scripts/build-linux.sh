#!/bin/bash
# In the build container: configure and build work/linux-VERSION, make the Debian packages.
set -euo pipefail
TOP=/w; . /w/scripts/common.sh
V=$1; SRC=$WORK/linux-$V; B=$WORK/build/linux-$V
export ARCH=arm64 CROSS_COMPILE=aarch64-linux-gnu- KBUILD_BUILD_USER=build KBUILD_BUILD_HOST=wd-monarch
export KBUILD_BUILD_TIMESTAMP="$(git -C "$SRC" log -1 --format=%ci)"
mkdir -p "$B"
log "configure Linux $V: arm64 defconfig + config/linux-wd-monarch.config"
"$SRC/scripts/kconfig/merge_config.sh" -O "$B" -m "$SRC/arch/arm64/configs/defconfig" "$TOP/config/linux-wd-monarch.config" > "$B/merge.log"
make -s -C "$SRC" O="$B" olddefconfig
python3 "$TOP/scripts/check-config.py" "$TOP/config/linux-wd-monarch.config" "$B/.config"
REL=$(make -s -C "$SRC" O="$B" LOCALVERSION= kernelrelease)
log "build $REL ($JOBS jobs)"
rm -f "$WORK"/build/*.deb "$WORK"/build/*.buildinfo "$WORK"/build/*.changes
make -s -C "$SRC" O="$B" -j"$JOBS" KDEB_PKGVERSION="$V-$PKGREV" KBUILD_DEBARCH=arm64 DPKG_FLAGS=-d LOCALVERSION= \
	DEBFULLNAME="${MAINT% <*}" DEBEMAIL="$(echo "$MAINT" | sed 's/.*<\(.*\)>/\1/')" bindeb-pkg
rm -f "$OUT"/debs/linux-image-*.deb "$OUT"/debs/linux-headers-*.deb "$OUT"/debs/linux-libc-dev_*.deb
mv "$WORK"/build/linux-image-"$REL"_*.deb "$WORK"/build/linux-headers-"$REL"_*.deb "$WORK"/build/linux-libc-dev_*.deb "$OUT/debs/"
rm -f "$WORK"/build/linux-image-*-dbg_*.deb

# linux-image-wd-monarch always depends on the newest kernel, so that "apt upgrade" gets it.
D=$(mktemp -d); mkdir -p "$D/DEBIAN" "$D/usr/share/doc/linux-image-wd-monarch"
cat > "$D/DEBIAN/control" <<X
Package: linux-image-wd-monarch
Version: $V-$PKGREV
Architecture: arm64
Maintainer: $MAINT
Depends: linux-image-$REL (= $V-$PKGREV), wd-monarch-tools
Section: kernel
Priority: optional
Description: Linux for the WD My Cloud Home (latest)
 Depends on the newest Linux kernel built for the Western Digital My Cloud Home (Realtek
 RTD1295, "Monarch").  Install it to get new kernels with "apt upgrade".
X
printf 'Linux %s with the patches in https://github.com/ (see the project README).\nLicense: GPL-2.0\n' "$V" > "$D/usr/share/doc/linux-image-wd-monarch/copyright"
dpkg-deb --root-owner-group -Zxz -b "$D" "$OUT/debs/linux-image-wd-monarch_$V-${PKGREV}_arm64.deb" >/dev/null
rm -rf "$D"
cp "$B/.config" "$OUT/config-$REL"
log "Linux $REL done"
