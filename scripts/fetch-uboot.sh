#!/bin/bash
# Get U-Boot VERSION (the git tag vVERSION) to work/u-boot-VERSION and apply the patches.
set -euo pipefail
. "$(dirname "$0")/common.sh"
V=$1; SRC=$WORK/u-boot-$V
P=$(patch_dir u-boot "$V")
if [ -d "$SRC/.git" ] && [ "$(cat "$SRC/.patches" 2>/dev/null)" = "$(cat "$P"/*.patch | sha256sum)" ]; then
	log "$SRC is up to date"; exit 0
fi
log "get U-Boot v$V and apply $(ls "$P"/*.patch | wc -l) patches from $P"
rm -rf "$SRC"
git -c advice.detachedHead=false clone -q --depth 1 --branch "v$V" $UBOOT_GIT "$SRC"
cd "$SRC"
for p in "$P"/*.patch; do
	git -c user.name=build -c user.email=build@localhost am -q --3way "$p" || die "$(basename "$p") does not apply to U-Boot $V. Fix it in $SRC (git am), then export the series to $TOP/patches/u-boot/$V"
done
cat "$P"/*.patch | sha256sum > .patches
