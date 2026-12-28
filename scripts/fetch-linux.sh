#!/bin/bash
# Download Linux VERSION, check it, unpack it to work/linux-VERSION and apply the patches.
set -euo pipefail
. "$(dirname "$0")/common.sh"
V=$1; MAJOR=${V%%.*}
T=linux-$V.tar.xz; SRC=$WORK/linux-$V
if [ ! -s "$DL/$T" ]; then
	log "download $T"
	curl -fL --retry 3 -o "$DL/$T.part" "https://cdn.kernel.org/pub/linux/kernel/v$MAJOR.x/$T"
	mv "$DL/$T.part" "$DL/$T"
fi
curl -fsSL --retry 3 -o "$DL/sha256sums-v$MAJOR.x.asc" "https://cdn.kernel.org/pub/linux/kernel/v$MAJOR.x/sha256sums.asc"
(cd "$DL" && grep " $T\$" "sha256sums-v$MAJOR.x.asc" | sha256sum -c --quiet -) || die "checksum of $T"
P=$(patch_dir linux "$V")
if [ -d "$SRC/.git" ] && [ "$(cat "$SRC/.patches" 2>/dev/null)" = "$(cat "$P"/*.patch | sha256sum)" ]; then
	log "$SRC is up to date"; exit 0
fi
log "unpack and patch $SRC with $(ls "$P"/*.patch | wc -l) patches from $P"
rm -rf "$SRC"; mkdir -p "$SRC"
tar -C "$SRC" --strip-components=1 -xf "$DL/$T"
cd "$SRC"
g() { git -c user.name=build -c user.email=build@localhost -c advice.detachedHead=false "$@"; }
g init -q; g add -A; g commit -qm "linux-$V"
for p in "$P"/*.patch; do
	g am -q --3way "$p" || die "$(basename "$p") does not apply to Linux $V. Fix it in $SRC (git am), then export the series with: git format-patch -o $TOP/patches/linux/$(echo "$V" | cut -d. -f1,2) HEAD~N"
done
cat "$P"/*.patch | sha256sum > .patches
