#!/bin/bash
# Copy repo/public to where the web server serves it.  Only changed files are copied; files
# that are no longer in repo/public are deleted there.
#   repo/publish.sh /mnt/nas/apt               a mounted share (SMB/NFS) or a local folder
#   repo/publish.sh admin@nas.local:/mnt/tank/apt   over SSH
set -euo pipefail
DEST=${1:?usage: repo/publish.sh DESTINATION (a folder or user@host:/path)}
SRC=$(cd "$(dirname "$0")" && pwd)/public
[ -s "$SRC/dists/stable/InRelease" ] || { echo "ERROR: run repo/make-repo.sh first" >&2; exit 1; }
command -v rsync >/dev/null || { echo "ERROR: rsync is needed" >&2; exit 1; }
# the pool first, so that no index ever names a package that is not there yet
rsync -rlt --chmod=Da+rx,Fa+r "$SRC/pool" "$SRC/wd-monarch.asc" "$SRC/index.html" "$DEST/"
rsync -rlt --chmod=Da+rx,Fa+r --delete "$SRC/" "$DEST/"
echo "published to $DEST"
