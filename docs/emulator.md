# Testing without the box

`test/emulator/run.sh` runs QEMU's ZynqMP board (4 Cortex-A53) with a small bare-metal monitor
(`mon.c`, `start.S`) that answers the RTD1295 registers the code touches (UART, clock gates,
SATA/USB PHY handshakes, the reset button), and WD's real second-stage 64-bit U-Boot.  QEMU's
AHCI and USB controllers stand in for the box's.

What it can show: WD's second stage starts our U-Boot; U-Boot finds extlinux on a stick or a
disk; Linux starts on 4 CPUs, mounts the disks, and Debian reaches the login prompt; the
installer works; a disk made by the installer boots (by loading the images that its firmware
table lists, as WD's first stage would).  What it cannot show: WD's first (32-bit) stage, the
electrical side of SATA, USB and Ethernet, and anything the monitor only pretends.

## Setup

WD's 64-bit U-Boot is only in WD's GPL source package for the My Cloud Home, so it is not in
this repository:

```
test/emulator/prepare-stock.sh ~/Downloads/WD-GPL/uboot
```

This copies it to `test/emulator/stock/`, changes one instruction (QEMU starts it at EL1, the
box at EL2), and makes a test environment with a MAC address and a serial number.

## Runs

```
./build.sh && ./make-image.sh
cp out/wd-monarch-usb.img work/stick.img
BTN=1 USB=work/stick.img T=300 test/emulator/run.sh      # Debian from the stick, button held
test/emulator/test-install.sh                            # the installer, then a start from the disk
test/apt-test.sh                                         # the repository: apt install and upgrade
```

`test-install.sh` copies the image, puts the `install-to-disk` marker on it, runs the installer
with an empty 40 GB disk, checks the firmware table with `wdfwtable.py check`, takes the images
that mode B would load (`wdfwtable.py extract`) and starts them with only the disk attached.

The emulator has no stage 1, so `run.sh` loads files at the addresses stage 1 would use. Stop QEMU with `Ctrl-A X`.
The emulator's clock starts in the past, so `tar` and `make` may warn about future time stamps.
