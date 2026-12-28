# The firmware table (`VERONA__`)

WD's stage-1 U-Boot reads this table in `bootr` from **disk byte 0x4400** (sector 34), the
first sector after the GPT partition entries.  In WD's layout and in ours this is partition 1
(`FW_TABLE`, sectors 34–2047, 2014 sectors).  The tool
[`wdfwtable.py`](../packaging/wd-monarch-tools/usr/lib/wd-monarch/wdfwtable.py) makes and
checks it; its parser follows WD's C code (`rtk_plat_prepare_fw_image_from_SATA()`) and was
cross-checked with a C program that uses WD's own packed structures.

All numbers are **little endian** (WD's `BE32_TO_CPU` macro does nothing on ARM).

## Header: `fw_desc_table_v1_t`, 32 bytes

| Offset | Size | Field | Value |
|---|---|---|---|
| 0 | 8 | signature | `VERONA__` |
| 8 | 4 | checksum | byte sum of everything from `version` (offset 12) to the end of the lists |
| 12 | 1 | version | 1 |
| 13 | 7 | reserved | 0 |
| 20 | 4 | paddings | length of the table, rounded up to 512 |
| 24 | 4 | part_list_len | bytes of partition entries (0 in this project) |
| 28 | 4 | fw_list_len | bytes of firmware entries |

Then `part_list_len` bytes of partition entries (48 bytes each), then `fw_list_len` bytes of
firmware entries.

## Firmware entry: `fw_desc_entry_v1_t`, 32 bytes

| Offset | Size | Field | Meaning |
|---|---|---|---|
| 0 | 1 | type | see below |
| 1 | 1 | options | bit 6: LZMA compressed, bit 7: read only |
| 2 | 4 | version | 0 |
| 6 | 4 | target_addr | where the image is loaded |
| 10 | 4 | offset | **absolute disk byte offset** of the image |
| 14 | 4 | length | image length in bytes |
| 18 | 4 | paddings | length rounded up to 512 |
| 22 | 4 | checksum | byte sum of the image (32 bits) |
| 26 | 6 | reserved | 0 |

A wrong image checksum makes `bootr` fall back to the USB rescue.

## Types and boot modes

| Mode (`cbr` / bootConfig) | Kernel | Device tree | Rootfs |
|---|---|---|---|
| A (normal) | 2 KERNEL | 4 KERNEL_DT | 6 KERNEL_ROOTFS |
| B (rescue) | 43 RESCUE_KERNEL | 3 RESCUE_DT | 5 RESCUE_ROOTFS |
| golden | 31 GOLD_KERNEL | 32 GOLD_RESCUE_DT | 33 GOLD_RESCUE_ROOTFS |

Stock tables have 13 entries (with audio firmware at 0x01b00000), all read only, version 0.
The load addresses are: kernel 0x03000000, device tree 0x01f00000, rootfs 0x02200000.

## The table this project writes

9 entries: modes A, B and golden all point to the **same** three images, so whatever mode WD's
code picks, it loads our U-Boot.  The images live in partition 2 (`WD_UBOOT`, 64 MiB), each on a
1 MiB boundary:

| Image | Offset in the slot | Content |
|---|---|---|
| kernel | 0 | our `u-boot.bin` |
| device tree | 1 MiB | the Linux device tree, padded with `dtc -p 8192` |
| rootfs | 2 MiB | a 4 KiB dummy |

Partition 2 has **two 32 MiB slots**.  `wd-update-uboot` writes a new U-Boot to the slot that
the table does not use, reads it back, and only then rewrites the table to point at it.  A power
cut during the update leaves the old table (old U-Boot) or, in the worst case, a table with a
bad checksum, after which WD's code starts the USB rescue.

```
python3 wdfwtable.py check /dev/sda          # parse the table, check every image's checksum
python3 wdfwtable.py extract /dev/sda B out/ # write the images that mode B would load
```

The read-only flag is 0 in our table (stock: 1); WD's loader does not look at it.
