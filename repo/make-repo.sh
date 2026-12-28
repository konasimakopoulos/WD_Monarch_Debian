#!/bin/bash
# Make (or update) a signed apt repository in repo/public from the packages in out/debs.
# repo/public is a plain folder of static files: copy it to any web server (publish.sh).
#   repo/make-repo.sh               add out/debs/*.deb, keep the 3 newest versions of each package
#   KEEP=5 repo/make-repo.sh
# The signing key is made on the first run in repo/keys (keep it, and keep it private: a new
# key means every box needs the new public key).  The public key is repo/public/wd-monarch.asc.
set -euo pipefail
. "$(dirname "$0")/../scripts/common.sh"
if [ "${1:-}" != in-container ]; then
	ls "$OUT"/debs/*.deb >/dev/null 2>&1 || die "no packages in out/debs, run ./build.sh first"
	docker build -q -t "$IMAGE" "$TOP/docker" >/dev/null
	exec docker run --rm -u "$(id -u):$(id -g)" -e HOME=/tmp -e KEEP -e MAINT -e DEBS -e PUB -v "$TOP:/w" -w /w "$IMAGE" \
		bash /w/repo/make-repo.sh in-container
fi
KEEP=${KEEP:-3}
PUB=${PUB:-/w/repo/public} KEYS=/w/repo/keys DEBS=${DEBS:-/w/out/debs}
export GNUPGHOME=$KEYS/gnupg
mkdir -p "$PUB/pool/main" "$PUB/dists/stable/main/binary-arm64" "$GNUPGHOME"
chmod 700 "$KEYS" "$GNUPGHOME"
if [ ! -s "$KEYS/key-id" ]; then
	log "making the signing key in repo/keys"
	gpg --batch --pinentry-mode loopback --passphrase '' --quick-gen-key "$MAINT" ed25519 sign never 2>/dev/null
	gpg --batch --list-secret-keys --with-colons | awk -F: '$1=="fpr"{print $10; exit}' > "$KEYS/key-id"
fi
KEY=$(cat "$KEYS/key-id")
gpg --batch --armor --export "$KEY" > "$PUB/wd-monarch.asc"
cp /w/repo/setup-client.sh "$PUB/"

log "adding packages"
cp -u "$DEBS"/*.deb "$PUB/pool/main/"
# keep the newest KEEP versions of each package (linux-image-7.4.0-wd-monarch etc. are each
# one package, so old kernels go when KEEP newer kernel packages exist)
cd "$PUB/pool/main"
declare -A seen
for f in $(for d in *.deb; do
		printf '%s %s %s\n' "$(dpkg-deb -f "$d" Package)" "$(dpkg-deb -f "$d" Version)" "$d"
	done | sort -k1,1 -k2,2Vr | awk '{print $1"|"$3}'); do
	p=${f%%|*}; d=${f#*|}
	seen[$p]=$(( ${seen[$p]:-0} + 1 ))
	[ ${seen[$p]} -le $KEEP ] || { echo "removing old $d"; rm -f "$d"; }
done
for p in linux-image linux-headers; do	# the same for whole kernel releases
	ls ${p}-*-wd-monarch_*.deb 2>/dev/null | grep -v '^linux-image-wd-monarch' |
		sort -V | head -n -"$KEEP" | while read -r d; do echo "removing old $d"; rm -f "$d"; done
done
cd "$PUB"
apt-ftparchive --arch arm64 packages pool > dists/stable/main/binary-arm64/Packages
for p in dists/stable/main/binary-arm64/Packages; do gzip -9nkf "$p"; xz -kf "$p"; done
apt-ftparchive \
	-o APT::FTPArchive::Release::Origin=wd-monarch -o APT::FTPArchive::Release::Label=wd-monarch \
	-o APT::FTPArchive::Release::Suite=stable -o APT::FTPArchive::Release::Codename=stable \
	-o APT::FTPArchive::Release::Architectures=arm64 -o APT::FTPArchive::Release::Components=main \
	-o APT::FTPArchive::Release::Description="Linux and U-Boot for the WD My Cloud Home" \
	release dists/stable > dists/stable/Release.new
mv dists/stable/Release.new dists/stable/Release
rm -f dists/stable/InRelease dists/stable/Release.gpg
gpg --batch --yes -u "$KEY" --clearsign -o dists/stable/InRelease dists/stable/Release
gpg --batch --yes -u "$KEY" -abs -o dists/stable/Release.gpg dists/stable/Release
cat > index.html <<X
<!DOCTYPE html><meta charset="utf-8"><title>wd-monarch apt repository</title>
<h1>Linux and U-Boot for the WD My Cloud Home</h1>
<p>Add it on the box with <code>repo/setup-client.sh</code> from the project, or by hand:</p>
<pre>sudo curl -fsSLo /etc/apt/keyrings/wd-monarch.asc http://THIS-SERVER/wd-monarch.asc
Types: deb
URIs: http://THIS-SERVER
Suites: stable
Components: main
Signed-By: /etc/apt/keyrings/wd-monarch.asc</pre>
<p>Packages: $(ls pool/main | sed 's/_.*//' | sort -u | tr '\n' ' ')</p>
X
chmod -R a+rX "$PUB"
log "repository in ${PUB#/w/}: $(ls pool/main | wc -l) packages, key $KEY"
