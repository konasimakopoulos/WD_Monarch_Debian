# Disk layouts

## WD's layout (stock, `rtkgpt gen V3`)

GPT with 24 partitions, all of type "Microsoft basic data".  Sizes from a real 320 GB disk.

| # | Name | Start sector | Size | Use |
|---|---|---|---|---|
| 1 | FW_TABLE | 34 | 2014 sectors | firmware table (see [firmware-table.md](firmware-table.md)) |
| 2 | KERNEL_A | 2048 | 32 MiB | kernel, mode A |
| 3 | ROOTFS_A | 67584 | 32 MiB | |
| 4 | ROOTFS_B | 133120 | 32 MiB | |
| 5 | FDT_A | 198656 | 1 MiB | |
| 6 | FDT_B | 200704 | 1 MiB | |
| 7 | AFW_A | 202752 | 4 MiB | audio firmware |
| 8 | KERNEL_B | 210944 | 32 MiB | kernel, mode B ("RescueKernel") |
| 9 | ROOTFS_GOLD | 276480 | 32 MiB | |
| 10 | FDT_GOLD | 342016 | 1 MiB | |
| 11 | AFW_B | 344064 | 4 MiB | |
| 12 | BOOTCODE32 | 352256 | 1 MiB | |
| 13 | BOOTCODE64 | 354304 | 1 MiB | |
| 14 | BL31 | 356352 | 1 MiB | |
| 15 | BL32 | 358400 | 1 MiB | |
| 16 | KERNEL_GOLD | 360448 | 32 MiB | |
| 17 | AFW_GOLD | 425984 | 4 MiB | |
| 18 | CONFIG | 434176 | 32 MiB | FAT, holds `bootConfig` |
| 19 | SYSTEM_A | 499712 | 800 MiB | Android system |
| 20 | SYSTEM_B | 2138112 | 800 MiB | |
| 21 | CACHE | 3776512 | 800 MiB | |
| 22 | DATA | 5414912 | 2 GiB | |
| 23 | SWAP | 9609216 | 2 GiB | |
| 24 | DISKVOLUME1 | 13803520 | the rest | user data |

The partitions are only a convenience for WD's updater: the boot loader itself reads only the
firmware table at sector 34 and, for the boot mode, partition 18.

## This project's layout (made by `wd-install-disk`)

| # | Name | Start | Size | Type | Mounted at |
|---|---|---|---|---|---|
| 1 | FW_TABLE | sector 34 | 2014 sectors | WD (8DA63339-0007-60C0-C436-083AC8230908) | — |
| 2 | WD_UBOOT | sector 2048 | 64 MiB (2 slots of 32 MiB) | WD | — |
| 3 | boot | | 512 MiB, ext4, *LegacyBIOSBootable* | Linux data | `/boot` |
| 4 | root | | 32 GiB, ext4 | Linux root (arm64) | `/` |
| 5 | swap | | 2 GiB | Linux swap | swap |
| 6 | home | | the rest, ext4 (no reserved blocks) | Linux home | `/home` |

On disks under 64 GiB, `/` gets half the disk and swap 1 GiB.  The installer needs at least
8 GiB.

* WD's loader reads partition 1 (the table) and the images in partition 2.
* There is no partition 18, so WD's code prints an error about `bootConfig` on each start and
  goes on with the `cbr` mode from its environment.  All modes load the same U-Boot.
* Our U-Boot finds partition 3 by its *LegacyBIOSBootable* flag and reads
  `extlinux/extlinux.conf`, the kernels and `dtbs/` from it.
* `/etc/fstab` uses PARTUUIDs; the kernel command line has `root=PARTUUID=…`.

The USB stick image uses an MBR: partition 1 FAT32 (256 MiB, mounted at `/boot/firmware`, holds
WD's three rescue files, the kernel and `extlinux/`), partition 2 ext4 (`/`).
