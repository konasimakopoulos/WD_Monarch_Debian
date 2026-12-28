# Build environment for the kernel, U-Boot, the Debian packages, the stick image and the apt repo.
FROM debian:trixie
RUN apt-get update && apt-get install -y --no-install-recommends \
 gcc-aarch64-linux-gnu libc6-dev-arm64-cross binutils-aarch64-linux-gnu gcc libc6-dev make bc \
 bison flex libssl-dev libelf-dev libdw-dev dpkg-dev debhelper rsync kmod cpio xz-utils zstd \
 python3 python3-dev python3-setuptools python3-yaml python3-pyelftools swig libgnutls28-dev \
 uuid-dev device-tree-compiler u-boot-tools git perl file pahole fakeroot ca-certificates curl \
 debootstrap qemu-user-static debian-archive-keyring fdisk dosfstools mtools e2fsprogs \
 apt-utils gnupg gpgv util-linux qemu-system-arm \
 && rm -rf /var/lib/apt/lists/*
