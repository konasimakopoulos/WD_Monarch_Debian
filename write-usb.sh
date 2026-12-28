#!/bin/bash
# Write out/wd-monarch-usb.img to a USB stick.  ERASES the stick.
#   sudo ./write-usb.sh /dev/sdX               a stick to start Debian from
#   sudo ./write-usb.sh --installer /dev/sdX   the same, but on its first start it ERASES the
#                                              internal disk, installs Debian there and powers off
set -euo pipefail
INSTALLER=0
[ "${1:-}" = --installer ] && { INSTALLER=1; shift; }
DEV=${1:-}
IMG=$(cd "$(dirname "$0")" && pwd)/out/wd-monarch-usb.img
die() { echo "ERROR: $*" >&2; exit 1; }
[ "$(id -u)" = 0 ] || die "run it with sudo"
[ -b "$DEV" ] || die "usage: sudo $0 /dev/sdX"
[ -s "$IMG" ] || die "$IMG is missing, run ./make-image.sh first"
# Only a whole USB disk, and never one that the running system uses.
if [ -z "${TEST_LOOP:-}" ]; then
	[ "$(lsblk -dno TYPE "$DEV")" = disk ] || die "$DEV is not a whole disk"
	[ "$(lsblk -dno TRAN "$DEV")" = usb ] || die "$DEV is not a USB disk"
fi
while read -r m; do
	case "$m" in ''|/run/media/*|/media/*|/mnt/*) ;; *) die "$DEV is in use at $m" ;; esac
done < <(lsblk -nro MOUNTPOINTS "$DEV" | sed 's/\\x0a/\n/g')
SIZE=$(stat -c %s "$IMG")
[ "$(blockdev --getsize64 "$DEV")" -ge "$SIZE" ] || die "$DEV is too small"
echo "This ERASES everything on:"
lsblk -o NAME,SIZE,TRAN,MODEL,LABEL,MOUNTPOINTS "$DEV"
read -rp "Type $DEV to continue: " a || true
[ "${a:-}" = "$DEV" ] || die "stopped, nothing was changed"
unmount() {
	lsblk -nrpo NAME "$DEV" | while read -r p; do
		while findmnt -S "$p" >/dev/null; do umount "$p"; done
	done
}
unmount
# With this lock udev ignores the stick, so the desktop does not mount it before the check.
exec 9<"$DEV"
flock -x 9
dd if="$IMG" of="$DEV" bs=4M oflag=direct conv=fsync status=progress
echo "Checking what was written ..."
blockdev --flushbufs "$DEV"
cmp -n "$SIZE" "$IMG" "$DEV" || die "the stick does not have the same data, try another stick"
flock -u 9
exec 9<&-
blockdev --rereadpt "$DEV" 2>/dev/null || true
sleep 3
unmount	# the desktop can have mounted it
if [ $INSTALLER = 1 ]; then
	echo
	echo "INSTALLER: when the box starts from this stick, it ERASES the box's internal disk."
	read -rp "Type ERASE to make this an installer stick: " a || true
	if [ "${a:-}" = ERASE ]; then
		M=$(mktemp -d)
		mount -t vfat "${DEV}1" "$M" 2>/dev/null || mount -t vfat "${DEV}p1" "$M"
		echo "Made by write-usb.sh --installer on $(date)" > "$M/install-to-disk"
		umount "$M"; rmdir "$M"; sync
		echo "This is now an installer stick."
	else
		echo "Not an installer: the stick only starts Debian."
	fi
fi
echo "Done. You can remove the stick."
