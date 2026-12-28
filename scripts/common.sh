# Shared settings. Sourced by build.sh and the scripts it runs in the container.
TOP=${TOP:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}
WORK=${WORK:-$TOP/work}        # sources and build trees
OUT=${OUT:-$TOP/out}           # packages and images
DL=${DL:-$TOP/dl}              # downloaded tarballs
IMAGE=wd-monarch-build         # Docker image
JOBS=${JOBS:-$(nproc)}
PKGREV=${PKGREV:-1}            # Debian revision of the packages
UBOOT_GIT=${UBOOT_GIT:-https://source.denx.de/u-boot/u-boot.git}   # mirror: https://github.com/u-boot/u-boot.git
MAINT="${MAINT:-WD My Cloud Home Debian port <root@localhost>}"
die() { echo "ERROR: $*" >&2; exit 1; }
log() { echo "== $*"; }

# Run a command in the build container, as the calling user, with the project at /w.
in_docker() {
	docker run --rm -u "$(id -u):$(id -g)" -e HOME=/tmp -e JOBS -e PKGREV -e MAINT \
		-v "$TOP:/w" -w /w "$IMAGE" "$@"
}

# The patch directory for a version: the same series, or else the newest older one.
patch_dir() {	# patch_dir linux|u-boot VERSION
	local base=$TOP/patches/$1 want=$2 best=""
	local series=$want
	[ "$1" = linux ] && series=$(echo "$want" | cut -d. -f1,2)
	[ -d "$base/$series" ] && { echo "$base/$series"; return; }
	for d in $(ls "$base" | sort -V); do
		[ "$(printf '%s\n%s\n' "$d" "$series" | sort -V | head -1)" = "$d" ] && best=$d
	done
	[ -n "$best" ] || best=$(ls "$base" | sort -V | head -1)	# else the oldest newer one
	[ -n "$best" ] || die "no patches in $base"
	echo "WARNING: no patches for $1 $series, trying the $best ones" >&2
	echo "$base/$best"
}
