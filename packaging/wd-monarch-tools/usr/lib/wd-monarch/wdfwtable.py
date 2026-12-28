#!/usr/bin/env python3
"""Make or check the firmware table that the stock WD My Cloud Home boot loader reads.

The 32-bit stock U-Boot (`bootr`, common/cmd_boot.c in WD's GPL U-Boot) reads this
table from byte 0x4400 of the SATA disk (sector 34, GPT partition 1).  It loads every
image that the table lists for the current boot mode to its address, checks its byte
sum, and starts the second U-Boot, which boots the "kernel" with the "device tree".
Here the "kernel" is our U-Boot 2026.10 (sata.uImage).

  wdfwtable.py make TABLE IMAGES OFFSET UBOOT DTB ROOTFS
      TABLE  = output, the content of partition 1 (2014 sectors)
      IMAGES = output, the content of the partition that starts at byte OFFSET
  wdfwtable.py check DISK_OR_TABLE [--table-only]
      parse a table as WD's code does, and with a whole disk image check the images too
  wdfwtable.py kernel-offset DISK
      print the disk offset of the first kernel image (empty if there is no valid table)
  wdfwtable.py extract DISK MODE OUTDIR
      write the images of a boot mode (A, B or GOLD) as WD's code would load them

All numbers are little endian (WD's BE32_TO_CPU is a no-op on ARM), as in
github.com/sgissi/wdmch-tools, which reads tables of real disks.
"""
import os
import struct
import sys

TABLE_OFFSET = 0x4400
TABLE_SECTORS = 2014            # sectors 34 .. 2047
SIGNATURE = b"VERONA__"
VERSION_1 = 0x01
HEAD = struct.Struct("<8sIB7sIII")              # fw_desc_table_v1_t, 32 bytes
ENTRY = struct.Struct("<BBIIIIII6s")            # fw_desc_entry_v1_t, 32 bytes
PART_SIZE = 48                                  # part_desc_entry_v1_t

# fw_type_code_t (arch-rtd1295/fw_info.h)
KERNEL, RESCUE_DT, KERNEL_DT, RESCUE_ROOTFS, KERNEL_ROOTFS = 2, 3, 4, 5, 6
GOLD_KERNEL, GOLD_RESCUE_DT, GOLD_RESCUE_ROOTFS = 31, 32, 33
RESCUE_KERNEL = 43
NAMES = {KERNEL: "Kernel", RESCUE_DT: "RescueDT", KERNEL_DT: "KernelDT",
         RESCUE_ROOTFS: "RescueRootFS", KERNEL_ROOTFS: "KernelRootFS",
         GOLD_KERNEL: "GoldKernel", GOLD_RESCUE_DT: "GoldRescueDT",
         GOLD_RESCUE_ROOTFS: "GoldRescueRootFS", RESCUE_KERNEL: "RescueKernel"}
# The types that WD's code loads in each boot mode (cbr=A normal, B rescue, golden)
MODES = {"A": (KERNEL, KERNEL_DT, KERNEL_ROOTFS),
         "B": (RESCUE_KERNEL, RESCUE_DT, RESCUE_ROOTFS),
         "GOLD": (GOLD_KERNEL, GOLD_RESCUE_DT, GOLD_RESCUE_ROOTFS)}
# Load addresses used by WD's firmware and by the USB rescue boot
ADDR_KERNEL, ADDR_DT, ADDR_ROOTFS = 0x03000000, 0x01F00000, 0x02200000
OPT_LZMA = 1 << 6


def bsum(data):
    return sum(data) & 0xFFFFFFFF


def pad512(n):
    return (n + 511) // 512 * 512


def make(table_out, images_out, offset, uboot, dtb, rootfs):
    blobs = [open(p, "rb").read() for p in (uboot, dtb, rootfs)]
    # each image starts on a 1 MiB boundary inside the partition
    rel, pos = [], 0
    for b in blobs:
        rel.append(pos)
        pos += (len(b) + 0xFFFFF) // 0x100000 * 0x100000
    entries = b""
    for mode in ("A", "B", "GOLD"):
        for t, b, r, addr in zip(MODES[mode], blobs, rel, (ADDR_KERNEL, ADDR_DT, ADDR_ROOTFS)):
            entries += ENTRY.pack(t, 0, 0, addr, offset + r, len(b), pad512(len(b)),
                                  bsum(b), b"\0" * 6)
    total = HEAD.size + len(entries)
    paddings = pad512(total)
    body = struct.pack("<B7sIII", VERSION_1, b"\0" * 7, paddings, 0, len(entries))
    checksum = bsum(body + entries)     # from "version" to the end of the fw list
    table = SIGNATURE + struct.pack("<I", checksum) + body + entries
    table += b"\0" * (TABLE_SECTORS * 512 - len(table))
    open(table_out, "wb").write(table)
    with open(images_out, "wb") as f:
        for b, r in zip(blobs, rel):
            f.seek(r)
            f.write(b)
    print("table: %d entries, checksum 0x%08x; images: %d bytes" % (len(entries) // ENTRY.size, checksum, pos))


def parse(data):
    """Parse the table as rtk_plat_prepare_fw_image_from_SATA() does. Returns the entries."""
    sig, checksum, version, _res, paddings, part_len, fw_len = HEAD.unpack_from(data, 0)
    if sig != SIGNATURE:
        raise ValueError("signature %r is not %r" % (sig, SIGNATURE))
    if version != VERSION_1:
        raise ValueError("version 0x%x is not supported by WD's code" % version)
    if paddings > len(data):
        raise ValueError("table longer (%d) than the data read" % paddings)
    calc = bsum(data[12:HEAD.size + part_len + fw_len])
    if calc != checksum:
        raise ValueError("table checksum 0x%08x, computed 0x%08x" % (checksum, calc))
    if part_len % PART_SIZE or fw_len % ENTRY.size:
        raise ValueError("list lengths %d/%d are not whole entries" % (part_len, fw_len))
    base = HEAD.size + part_len
    out = []
    for i in range(fw_len // ENTRY.size):
        t, opt, ver, addr, off, length, padd, cs, _ = ENTRY.unpack_from(data, base + i * ENTRY.size)
        out.append(dict(type=t, name=NAMES.get(t, str(t)), lzma=bool(opt & OPT_LZMA), version=ver,
                        addr=addr, offset=off, length=length, paddings=padd, checksum=cs))
    return part_len // PART_SIZE, out


def read_table(path):
    with open(path, "rb") as f:
        f.seek(0, 2)
        size = f.tell()
        start = TABLE_OFFSET if size > TABLE_SECTORS * 512 + TABLE_OFFSET else 0
        f.seek(start)
        return start == TABLE_OFFSET, f.read(TABLE_SECTORS * 512)


def check(path, table_only=False):
    whole_disk, data = read_table(path)
    parts, entries = parse(data)
    print("%s: valid table, %d partition entries, %d images" % (path, parts, len(entries)))
    bad = 0
    for e in entries:
        mode = [m for m, ts in MODES.items() if e["type"] in ts]
        line = "  %-16s mode %-4s addr 0x%08x offset 0x%010x length %9d sum 0x%08x%s" % (
            e["name"], ",".join(mode) or "-", e["addr"], e["offset"], e["length"], e["checksum"],
            " lzma" if e["lzma"] else "")
        if whole_disk and not table_only and e["addr"]:
            with open(path, "rb") as f:
                f.seek(e["offset"] // 512 * 512)
                ok = bsum(f.read(e["length"])) == e["checksum"]
            line += "  image OK" if ok else "  IMAGE CHECKSUM FAILS"
            bad += not ok
        print(line)
    return bad


def extract(path, mode, outdir):
    _, data = read_table(path)
    _, entries = parse(data)
    os.makedirs(outdir, exist_ok=True)
    names = dict(zip(MODES[mode], ("kernel", "dtb", "rootfs")))
    found = 0
    with open(path, "rb") as f:
        for e in entries:
            if e["type"] in names and e["addr"]:
                f.seek(e["offset"] // 512 * 512)
                b = f.read(e["length"])
                if bsum(b) != e["checksum"]:
                    raise ValueError("%s: checksum fails, WD's code would fall back to USB" % e["name"])
                open(os.path.join(outdir, names[e["type"]]), "wb").write(b)
                print("%s -> %s at 0x%08x" % (e["name"], names[e["type"]], e["addr"]))
                found += 1
    if not found:
        raise ValueError("no images for mode %s" % mode)


if __name__ == "__main__":
    a = sys.argv[1:]
    if a[:1] == ["make"] and len(a) == 7:
        make(a[1], a[2], int(a[3], 0), a[4], a[5], a[6])
    elif a[:1] == ["check"] and len(a) in (2, 3):
        sys.exit(1 if check(a[1], a[2:] == ["--table-only"]) else 0)
    elif a[:1] == ["kernel-offset"] and len(a) == 2:
        # the disk offset of the first kernel image, nothing if the table is not valid
        try:
            k = [e for e in parse(read_table(a[1])[1])[1] if e["type"] in (KERNEL, RESCUE_KERNEL, GOLD_KERNEL)]
            print(k[0]["offset"] if k else "")
        except ValueError:
            print("")
    elif a[:1] == ["extract"] and len(a) == 4:
        extract(a[1], a[2].upper(), a[3])
    else:
        sys.exit(__doc__)
