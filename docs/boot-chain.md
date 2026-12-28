# How the My Cloud Home starts

Everything here comes from WD's GPL U-Boot source (`common/cmd_boot.c`, `common/cmd_rtkgpt.c`,
`board/realtek/`), from serial logs of the real box, and from the community work listed at the
end.  **This project never changes the SPI flash.**  WD's boot loader stays as it is and starts
our U-Boot as if it were its kernel, so a USB stick can always bring the box back.

```
SPI flash: WD U-Boot 2012.07 (32-bit, "Realtek>" prompt)
    ├─ reset button held at power on ──► USB rescue: loads 3 files from the stick's FAT partition
    └─ otherwise ──────────────────────► bootr: loads the images listed in the disk's firmware table
             │
             ▼
     WD U-Boot 2015.07 (64-bit, prebuilt, at 0x21000): booti 0x03000000 - 0x01F00000
             │
             ▼
     our U-Boot (in the place of the kernel, at 0x03000000)
             │  boot_targets = usb scsi dhcp  (a stick goes first)
             ▼
     extlinux.conf on the partition with the LegacyBIOSBootable flag ──► Linux + Debian
```

## Stage 1: WD's 32-bit U-Boot (SPI)

It sets up the DDR, reads the reset button and the environment, and then either:

* **USB rescue** (button held, or `go ru` typed at the first `Realtek>` prompt): it reads the
  first FAT partition of the USB stick and needs all three files:

  | File | Loaded to | In this project |
  |---|---|---|
  | `sata.uImage` | 0x03000000 | our U-Boot (`u-boot.bin`, a raw arm64 image) |
  | `rescue.sata.dtb` | 0x01F00000 | the Linux device tree, padded by 8 KiB (`dtc -p 8192`) |
  | `rescue.root.sata.cpio.gz_pad.img` | 0x02200000 | a dummy file (must exist) |

  > **Never put a file named `wd_uboot.bin` on the stick.**  The rescue code runs a file with
  > that name as its flash writer and would rewrite the SPI flash.

* **Disk boot** (`bootr`): see below.

## Stage 1, disk boot (`bootr`)

1. If the environment variable `gpt_ver` is lower than 3, WD's code writes a new 24-partition
   GPT (`rtkgpt gen V3`).  The boxes seen so far have `gpt_ver=3`, so this does not happen.
   It also happens in WD's DHCP rescue mode, but not in the USB rescue.
2. It reads the boot mode from `bootConfig`, a 10-byte file (e.g. `2:B:2:;`) on the FAT file
   system of partition 18 (`fatload sata 0:12`).  If there is none (as with this project's
   layout), it uses the environment variable `cbr` (A, B or golden) and its attempt to write
   `bootConfig` fails without harm, after an error message.
3. It reads the **firmware table** from disk byte 0x4400 (sector 34, right after the GPT
   entries; partition 1 FW_TABLE), checks its checksum, and loads every image that the table
   lists for the boot mode to its target address, checking each image's byte sum.  The format
   is in [firmware-table.md](firmware-table.md).  **Partitions are not used for this**: the
   table holds raw disk offsets.
4. If anything fails (no table, wrong checksum), it falls back to the USB rescue.  So a box
   whose disk does not boot still starts from the stick with the button held.
5. It starts the second stage.

The watchdog is switched off by WD's U-Boot; our kernel's watchdog driver stops it at probe.

## Stage 2: WD's 64-bit U-Boot 2015.07

Prebuilt binary (WD ships no source; it is
`examples/flash_writer_u/bootimage/u-boot64.bin` in the GPL package).  It runs `booti` on what
is at 0x03000000 with the device tree at 0x01F00000.

**The text_offset problem.**  This old `booti` moves the image to its `text_offset`.  Since
Linux 5.10 arm64 kernels have `text_offset = 0`, so the image would land on top of WD's own code
at address 0.  A kernel started directly by WD's U-Boot therefore needs
`CONFIG_RTD129X_IMAGE_IN_PLACE` (patch 0010), which gives the image a non-zero offset.  Our
U-Boot has a fitting header, so with our U-Boot in between any stock Debian-style kernel works.

## Stage 3: our U-Boot

U-Boot (2026.10 at the time of writing) with the patches in `patches/u-boot`.  It:

* reads the MAC address and serial number from WD's environment copy at 0x10000000;
* drives the serial port, SATA (AHCI), USB, Ethernet, the LED and the reset button;
* looks for a boot flow in the order **usb, scsi (SATA), dhcp**: a USB stick goes first;
* boots `extlinux/extlinux.conf` from the GPT partition with the *LegacyBIOSBootable* flag
  (on the disk: partition 3, `/boot`) or from the stick's FAT partition.

`extlinux.conf` is written by `wd-update-boot` (package `wd-monarch-tools`) every time a kernel
is installed or removed.  The newest kernel is the default; older ones stay in the menu, which
you can reach on the serial console.

## Rebooting

Once Debian is on the disk, `sudo reboot` is safe: the disk boot loads our U-Boot again.
Before that (Debian only on the stick), use `poweroff` and start with the button held, because a
plain reboot runs WD's `bootr`.

## Sources

* WD's GPL source for the My Cloud Home (U-Boot and Linux 4.9).
* [sgissi/wdmch-tools](https://github.com/sgissi/wdmch-tools): reads firmware tables of real disks.
* loetzimmer.de, "Debian on WD My Cloud Home single bay", parts 1–3 (2020–2021).
* fox-exe.ru, WD My Cloud Home notes.
