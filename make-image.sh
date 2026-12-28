#!/bin/bash
# Build out/wd-monarch-usb.img: Debian with the packages from out/debs, for a USB stick that
# WD's boot loader starts with the reset button held.  The same stick installs to the internal
# disk when write-usb.sh --installer wrote it.  Everything runs in Docker; nothing on the PC's
# disks is touched.
#   ./make-image.sh
#   REPO_URL=http://nas.local:8080 ./make-image.sh   also add your apt repository (repo/)
# Settings: SUITE (trixie), MIRROR, SIZE (3G), REPO_URL, REPO_KEY (default repo/public/wd-monarch.asc)
set -euo pipefail
. "$(dirname "$0")/scripts/common.sh"
if [ "${1:-}" != in-container ]; then
	ls "$OUT"/debs/linux-image-wd-monarch_*.deb "$OUT"/debs/u-boot-wd-monarch_*.deb "$OUT"/debs/wd-monarch-tools_*.deb >/dev/null ||
		die "the packages are missing in out/debs, run ./build.sh first"
	docker build -q -t "$IMAGE" "$TOP/docker" >/dev/null
	# SYS_ADMIN and the unconfined options are for the user namespace, see in_ns().
	exec docker run --rm --cap-add SYS_ADMIN --security-opt seccomp=unconfined \
		--security-opt apparmor=unconfined --security-opt systempaths=unconfined \
		-e SUITE -e MIRROR -e SIZE -e REPO_URL -e REPO_KEY -e OWNER="$(id -u):$(id -g)" \
		-v "$TOP:/w" "$IMAGE" bash /w/make-image.sh in-container
fi
SUITE=${SUITE:-trixie}
MIRROR=${MIRROR:-http://deb.debian.org/debian}
SIZE=${SIZE:-3G}
OUT=/w/out
# Run a command that starts arm64 programs.  They need an entry in binfmt_misc; a user
# namespace has its own, so the PC is not changed.
in_ns() {
	container=lxc unshare --user --map-users=0:0:65536 --map-groups=0:0:65536 --setuid 0 --setgid 0 \
		--mount --pid --fork --mount-proc bash -c '
		set -e
		mount -t binfmt_misc b /proc/sys/fs/binfmt_misc
		printf "%s" ":qemu-aarch64:M::\\x7fELF\\x02\\x01\\x01\\x00\\x00\\x00\\x00\\x00\\x00\\x00\\x00\\x00\\x02\\x00\\xb7\\x00:\\xff\\xff\\xff\\xff\\xff\\xff\\xff\\x00\\xff\\xff\\xff\\xff\\xff\\xff\\xff\\xff\\xfe\\xff\\xff\\xff:/usr/bin/qemu-aarch64-static:FPC" > /proc/sys/fs/binfmt_misc/register
		exec "$@"' in_ns "$@"
}
R=$(mktemp -d)/root
T=$(mktemp -d)
export LC_ALL=C.UTF-8
umask 022

log "Debian $SUITE"
in_ns debootstrap --arch=arm64 \
	--include=systemd-sysv,systemd-resolved,systemd-timesyncd,dbus,udev,kmod,openssh-server,sudo,avahi-daemon,libnss-mdns,ca-certificates,nano,less,iproute2,iputils-ping,ethtool,dosfstools,fdisk,e2fsprogs,python3-minimal,device-tree-compiler \
	"$SUITE" "$R" "$MIRROR"

log "our packages"
mkdir -p "$R/root/debs" "$R/boot/firmware"
latest() { ls "$OUT"/debs/$1_*.deb | sort -V | tail -1; }
for p in wd-monarch-tools linux-image-wd-monarch u-boot-wd-monarch; do cp "$(latest $p)" "$R/root/debs/"; done
cp "$(ls "$OUT"/debs/linux-image-*-wd-monarch_*.deb | grep -v -- '-dbg_' | sort -V | tail -1)" "$R/root/debs/"
# the kernel hook writes to /boot/firmware only when it is mounted, so here it writes nothing
in_ns chroot "$R" sh -c 'dpkg -i /root/debs/*.deb'
rm -rf "$R/root/debs" "$R"/var/cache/apt/archives/*.deb
KVER=$(ls "$R"/boot/vmlinuz-* | sed 's|.*/vmlinuz-||' | sort -V | tail -1)

log "settings"
DISKID=$(od -An -N4 -tx4 /dev/urandom | tr -d ' ')
echo mycloud > "$R/etc/hostname"
printf '127.0.0.1 localhost\n127.0.1.1 mycloud\n::1 localhost ip6-localhost\n' > "$R/etc/hosts"
cat > "$R/etc/fstab" <<X
PARTUUID=$DISKID-02  /               ext4  defaults,noatime  0 1
PARTUUID=$DISKID-01  /boot/firmware  vfat  defaults,nofail   0 2
X
cat > "$R/etc/systemd/network/20-wired.network" <<X
[Match]
Type=ether

[Network]
DHCP=yes
X
in_ns chroot "$R" systemctl enable systemd-networkd ssh avahi-daemon wd-install.service
in_ns chroot "$R" useradd -m -s /bin/bash -G sudo wd
# First password "wd".  It must be changed at the first login.
echo wd:wd | in_ns chroot "$R" chpasswd
in_ns chroot "$R" chage -d 0 wd
if [ -n "${REPO_URL:-}" ]; then
	K=${REPO_KEY:-/w/repo/public/wd-monarch.asc}
	[ -s "$K" ] || die "REPO_URL is set but $K is missing (run repo/make-repo.sh first)"
	mkdir -p "$R/etc/apt/keyrings"
	cp "$K" "$R/etc/apt/keyrings/wd-monarch.asc"
	printf 'Types: deb\nURIs: %s\nSuites: stable\nComponents: main\nArchitectures: arm64\nSigned-By: /etc/apt/keyrings/wd-monarch.asc\n' \
		"$REPO_URL" > "$R/etc/apt/sources.list.d/wd-monarch.sources"
	log "apt repository $REPO_URL added"
fi
# Every copy of the image makes its own machine ID and SSH keys.
: > "$R/etc/machine-id"
rm -f "$R"/etc/ssh/ssh_host_*_key "$R"/etc/ssh/ssh_host_*_key.pub
mkdir -p "$R/etc/systemd/system/ssh.service.d"
printf '[Service]\nExecStartPre=\nExecStartPre=/usr/bin/ssh-keygen -A\nExecStartPre=/usr/sbin/sshd -t\n' > "$R/etc/systemd/system/ssh.service.d/keys.conf"
mkdir -p "$R/var/log/journal"	# keep the logs on the stick

log "image"
I=$OUT/wd-monarch-usb.img
rm -f "$I"
truncate -s "$SIZE" "$I"
BYTES=$(stat -c %s "$I")
printf 'label: dos\nlabel-id: 0x%s\nstart=2048, size=524288, type=c, bootable\nstart=526336, type=83\n' "$DISKID" | sfdisk -q "$I"
B=$T/b; mkdir -p "$B"
# The FAT partition: the files that WD's USB rescue boot loads (the names are fixed), and
# what our U-Boot reads.  Never put a file named wd_uboot.bin here: WD's loader runs that as
# its flash writer.
cp "$R/usr/lib/u-boot/wd_monarch/u-boot.bin" "$B/sata.uImage"
dtc -q -I dtb -O dtb -p 8192 -o "$B/rescue.sata.dtb" "$R/usr/lib/linux-image-$KVER/realtek/rtd1295-wd-monarch.dtb"
printf 'not used, but the stock firmware wants this file\n' | dd of="$B/rescue.root.sata.cpio.gz_pad.img" bs=4096 conv=sync status=none
cp "$R/boot/vmlinuz-$KVER" "$B/"
mkdir -p "$B/extlinux" "$B/dtbs/realtek"
cp "$R/usr/lib/linux-image-$KVER/realtek/rtd1295-wd-monarch.dtb" "$B/dtbs/realtek/"
PRETTY=$(. "$R/etc/os-release"; echo "$PRETTY_NAME")
cat > "$B/extlinux/extlinux.conf" <<X
default l0
timeout 5
label l0
	menu label $PRETTY, Linux $KVER
	linux /vmlinuz-$KVER
	fdtdir /dtbs
	append console=ttyS0,115200n8 root=PARTUUID=$DISKID-02 rootwait rw
X
truncate -s 256M "$T/fat"
mkfs.vfat -F 32 -n WDBOOT "$T/fat" >/dev/null
mcopy -s -i "$T/fat" "$B"/* ::
dd if="$T/fat" of="$I" bs=1M seek=1 conv=notrunc status=none
mkfs.ext4 -q -L wdroot -d "$R" -E offset=$((526336 * 512)) "$I" $(((BYTES - 526336 * 512) / 1024))k
chown "$OWNER" "$I"
sync "$I"
log "made $I (Debian $SUITE, Linux $KVER)"
