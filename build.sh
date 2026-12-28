#!/bin/bash
# Build Linux and U-Boot for the WD My Cloud Home (Monarch) and pack them as Debian packages.
# Needs only Docker (and an internet connection for the sources).
#
#   ./build.sh                        newest stable Linux and newest U-Boot release
#   ./build.sh --linux 7.4 --uboot 2026.10
#   ./build.sh --only linux|uboot|tools
#   ./build.sh --force                rebuild even if out/debs has these versions
#
# Output in out/debs:
#   linux-image-<release>-wd-monarch_<version>-<rev>_arm64.deb   kernel, modules, device tree
#   linux-headers-…, linux-libc-dev_…                            from the kernel build
#   linux-image-wd-monarch_<version>-<rev>_arm64.deb             depends on the newest kernel, so
#                                                                that "apt upgrade" installs new ones
#   u-boot-wd-monarch_<version>-<rev>_arm64.deb                  U-Boot, its boot table and images
#   wd-monarch-tools_<version>_all.deb                           boot scripts, disk installer
set -euo pipefail
. "$(dirname "$0")/scripts/common.sh"
LINUX=latest UBOOT=latest ONLY=all FORCE=0
while [ $# -gt 0 ]; do
	case "$1" in
	--linux) LINUX=$2; shift 2 ;;
	--uboot) UBOOT=$2; shift 2 ;;
	--only) ONLY=$2; shift 2 ;;
	--force) FORCE=1; shift ;;
	-h|--help) sed -n '2,/^set -e/p' "$0" | sed 's/^# \{0,1\}//;$d'; exit 0 ;;
	*) die "unknown option $1 (see --help)" ;;
	esac
done
command -v docker >/dev/null || die "Docker is needed"
mkdir -p "$WORK" "$OUT/debs" "$DL"
log "Docker image $IMAGE"
docker build -q -t "$IMAGE" "$TOP/docker" >/dev/null

if [ "$LINUX" = latest ]; then
	LINUX=$(curl -fsSL https://www.kernel.org/releases.json |
		python3 -c 'import json,sys; print(json.load(sys.stdin)["latest_stable"]["version"])')
fi
if [ "$UBOOT" = latest ]; then
	UBOOT=$(git ls-remote --tags --refs $UBOOT_GIT 'v20*' |
		sed 's|.*/v||' | grep -E '^[0-9]{4}\.[0-9]{2}$' | sort -V | tail -1)
fi
log "Linux $LINUX, U-Boot $UBOOT"

case $ONLY in all|tools) in_docker bash scripts/pkg-tools.sh ;; esac
have() { [ $FORCE = 0 ] && [ -e "$OUT/debs/$1" ] && { log "$1 is already built (--force rebuilds it)"; }; }
case $ONLY in all|linux)
	have "linux-image-wd-monarch_$LINUX-${PKGREV}_arm64.deb" || {
	bash "$TOP/scripts/fetch-linux.sh" "$LINUX"
	in_docker bash scripts/build-linux.sh "$LINUX"; } ;;
esac
case $ONLY in all|uboot)
	have "u-boot-wd-monarch_$UBOOT-${PKGREV}_arm64.deb" || {
	bash "$TOP/scripts/fetch-uboot.sh" "$UBOOT"
	in_docker bash scripts/build-uboot.sh "$UBOOT"; } ;;
esac
log "Packages in $OUT/debs:"
ls -1 "$OUT/debs"
