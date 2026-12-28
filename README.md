# Debian for the WD My Cloud Home

Current Debian (13 "trixie") with a current mainline Linux kernel and U-Boot on the
**Western Digital My Cloud Home** (single bay, Realtek RTD1295, code name *Monarch*).

* Linux and U-Boot patches that add the RTD1295 and the box to unmodified upstream sources.
* One command builds the newest stable Linux and U-Boot as Debian packages, in Docker.
* A USB stick image that starts with the reset button held, and that can install Debian to the
  internal disk.
* A signed apt repository you host yourself (a folder plus nginx; TrueNAS SCALE recipe
  included), so the box gets new kernels with `apt upgrade`.
* **WD's boot loader in the SPI flash is never changed.**  It starts our U-Boot as if it were
  its kernel, so a USB stick can always bring the box back.

Tested on a real box: USB start, Ethernet, SATA, the disk installer, and starting from the
internal disk without the stick.  See [docs/hardware.md](docs/hardware.md) for what works.

## Quick start

You need Linux with Docker (nothing else is installed on the PC), a USB stick, and ideally a
3.3 V serial adapter.

```
git clone <this repository> && cd wd-monarch-debian
./build.sh                                   # Linux + U-Boot packages in out/debs (about 30 min)
./make-image.sh                              # out/wd-monarch-usb.img
sudo ./write-usb.sh --installer /dev/sdX     # type the device, then ERASE
```

Put the stick in the box, hold the reset button and connect the power.  After 30 seconds the
installer **erases the internal disk**, installs Debian and powers off (unplug the power within
the 30 seconds to stop it).  Remove the stick and start the box normally.  Then
`ssh wd@mycloud.local`, password `wd` (you must choose a new one).

Without `--installer` the stick only runs Debian, and the disk is not touched.

## Updates

```
repo/make-repo.sh                                         # signed apt repository in repo/public
repo/publish.sh admin@nas.local:/mnt/tank/apt/wd-monarch  # copy it to your web server
```

On the box: `sudo sh setup-client.sh http://nas.local:8080`, then `sudo apt upgrade` as usual.
Details, and the TrueNAS SCALE setup: [docs/apt-repository.md](docs/apt-repository.md).

## How it boots

```
WD U-Boot (SPI flash, unchanged) ─┬─ button: USB rescue files on the stick ─┐
                                  └─ firmware table on the disk ────────────┤
                                                                            ▼
                       WD 64-bit U-Boot ──► our U-Boot ──► extlinux ──► Linux ──► Debian
```

The disk layout: WD's firmware table at sector 34, our U-Boot in two slots, then `/boot`, `/`,
swap and `/home`.  [docs/boot-chain.md](docs/boot-chain.md),
[docs/firmware-table.md](docs/firmware-table.md), [docs/disk-layout.md](docs/disk-layout.md).

## Repository layout

| Path | Content |
|---|---|
| `build.sh` | builds the packages ([docs/building.md](docs/building.md)) |
| `make-image.sh`, `write-usb.sh` | the USB stick ([docs/installing.md](docs/installing.md)) |
| `patches/linux/<series>`, `patches/u-boot/<release>` | the patch series ([docs/patches.md](docs/patches.md)) |
| `config/` | kernel configuration fragment |
| `packaging/wd-monarch-tools/` | boot, U-Boot update and installer scripts on the box |
| `repo/` | apt repository scripts, `repo/nas/compose.yaml` for the web server |
| `test/` | emulator ([docs/emulator.md](docs/emulator.md)) and package tests |
| `docker/` | the build container |
| `docs/` | all documentation ([docs/README.md](docs/README.md)) |
| `reference/` | WD's kernel changes against Linux 4.9.330, the starting point of the patches |

## Licence

GPL-2.0 (see [LICENSE](LICENSE)), as the Linux kernel and U-Boot the patches apply to.  The
patches are derived from WD's GPL source release for the My Cloud Home.  This project is not
affiliated with Western Digital; "WD" and "My Cloud" are their trademarks.  Using it erases
WD's software from the disk; you do so at your own risk.

## Credits

Community work this builds on: [sgissi/wdmch-tools](https://github.com/sgissi/wdmch-tools)
(firmware table), the loetzimmer.de series "Debian on WD My Cloud Home single bay" (2020–2021),
and fox-exe.ru's My Cloud Home notes.
