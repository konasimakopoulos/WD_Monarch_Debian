# Building

Everything runs in a Docker container (`docker/Dockerfile`, Debian trixie with the arm64 cross
compiler).  The PC needs only Docker, git and an internet connection.

## Packages

```
./build.sh                                  # newest stable Linux (kernel.org) and newest U-Boot release
./build.sh --linux 7.4 --uboot 2026.10      # given versions
./build.sh --only linux                     # or uboot, or tools
```

What happens:

1. `scripts/fetch-linux.sh` downloads `linux-VERSION.tar.xz` from cdn.kernel.org, checks it
   against kernel.org's `sha256sums.asc`, unpacks it to `work/linux-VERSION` (a git repository)
   and applies `patches/linux/SERIES/*.patch` with `git am`.  SERIES is the major.minor version;
   if there is no folder for it, the newest older one is used (with a warning).
2. `scripts/build-linux.sh` merges arm64 `defconfig` with `config/linux-wd-monarch.config`,
   checks with `scripts/check-config.py` that the options the box needs are set, and runs
   `make bindeb-pkg`.
3. `scripts/fetch-uboot.sh` clones the tag `vVERSION` from source.denx.de and applies
   `patches/u-boot/VERSION`; `scripts/build-uboot.sh` builds `wd_monarch_defconfig`.
4. `scripts/pkg-tools.sh` packs `packaging/wd-monarch-tools`.

Results in `out/debs`:

| Package | Content |
|---|---|
| `linux-image-X.Y.Z-wd-monarch` | kernel, modules, device tree (`/usr/lib/linux-image-*/realtek/`) |
| `linux-headers-X.Y.Z-wd-monarch` | headers for out-of-tree modules |
| `linux-libc-dev` | user-space kernel headers |
| `linux-image-wd-monarch` | metapackage: depends on the newest kernel, so `apt upgrade` installs new ones |
| `u-boot-wd-monarch` | `u-boot.bin` in `/usr/lib/u-boot/wd_monarch`; written to the disk by `wd-update-uboot` |
| `wd-monarch-tools` | `wd-update-boot`, `wd-update-uboot`, `wd-install-disk`, `wdfwtable.py`, kernel hooks |

Settings (environment): `JOBS` (parallel jobs), `PKGREV` (Debian revision, default 1; raise it
to rebuild the same version), `MAINT` (maintainer field).

Bump `VERSION` when `packaging/wd-monarch-tools` changes.

## The USB image

```
./make-image.sh                                  # out/wd-monarch-usb.img, 3 GB
REPO_URL=http://nas.local:8080 ./make-image.sh   # with your apt repository already set up
```

It runs `debootstrap` for arm64 (through qemu-user in a user namespace of the container, so the
PC's binfmt settings are not changed), installs the packages from `out/debs`, and writes an MBR
image: FAT32 with WD's three rescue files and extlinux, ext4 with Debian.  Settings: `SUITE`
(trixie), `MIRROR`, `SIZE`.

The system: host name `mycloud`, user `wd` with password `wd` (it must be changed at the first
login), SSH, mDNS (`mycloud.local`), DHCP on Ethernet, systemd-networkd.

## Writing the stick

```
sudo ./write-usb.sh /dev/sdX               # a stick to start Debian from
sudo ./write-usb.sh --installer /dev/sdX   # the same, and it installs to the internal disk
```

It only accepts a whole USB disk that is not in use, asks you to type the device name, writes
and reads back the image.  With `--installer` it also asks you to type `ERASE` and then puts
the marker file `install-to-disk` on the FAT partition.

## Folders

| Folder | Content |
|---|---|
| `patches/` | patch series for Linux and U-Boot (`git am`) |
| `config/` | the kernel configuration fragment |
| `packaging/` | files of the `wd-monarch-tools` package |
| `scripts/` | build steps (called by `build.sh`) |
| `repo/` | apt repository scripts and the NAS web server setup |
| `test/emulator/` | QEMU setup (see [emulator.md](emulator.md)) |
| `work/`, `dl/`, `out/` | sources, downloads, results (not in git) |
