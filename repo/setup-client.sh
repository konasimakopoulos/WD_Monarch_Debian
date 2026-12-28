#!/bin/sh
# On the My Cloud Home: use the wd-monarch apt repository at URL.
#   sudo sh setup-client.sh http://nas.local:8080
# Then "sudo apt update && sudo apt upgrade" installs new kernels and U-Boot packages.
set -e
URL=${1:?usage: sudo sh setup-client.sh http://SERVER[:PORT]}
URL=${URL%/}
[ "$(id -u)" = 0 ] || { echo "run it with sudo" >&2; exit 1; }
mkdir -p /etc/apt/keyrings
if command -v curl >/dev/null; then curl -fsSL "$URL/wd-monarch.asc" -o /etc/apt/keyrings/wd-monarch.asc.new
else wget -qO /etc/apt/keyrings/wd-monarch.asc.new "$URL/wd-monarch.asc"; fi
grep -q 'BEGIN PGP PUBLIC KEY' /etc/apt/keyrings/wd-monarch.asc.new || { echo "no key at $URL/wd-monarch.asc" >&2; exit 1; }
mv /etc/apt/keyrings/wd-monarch.asc.new /etc/apt/keyrings/wd-monarch.asc
cat > /etc/apt/sources.list.d/wd-monarch.sources <<X
Types: deb
URIs: $URL
Suites: stable
Components: main
Architectures: arm64
Signed-By: /etc/apt/keyrings/wd-monarch.asc
X
apt-get update
# the metapackage that follows the newest kernel
apt-get install -y linux-image-wd-monarch u-boot-wd-monarch wd-monarch-tools
echo "Done. \"sudo apt upgrade\" now also brings new kernels; after a U-Boot update run \"sudo wd-update-uboot\"."
