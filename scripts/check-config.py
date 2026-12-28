#!/usr/bin/env python3
"""Compare a config fragment with a full .config and print what the build did not take.
Exit status 1 if an option that the hardware needs is missing."""
import re
import sys

NEEDED = {"CONFIG_ARCH_REALTEK", "CONFIG_RTD129X_SMP", "CONFIG_RTD129X_IMAGE_IN_PLACE",
          "CONFIG_RTD129X_RBUS_SYNC", "CONFIG_RTD129X_INTC", "CONFIG_CLK_RTD1295",
          "CONFIG_SERIAL_8250_DW", "CONFIG_AHCI_RTK", "CONFIG_PHY_RTK_RTD_SATA", "CONFIG_EXT4_FS"}


def read(path):
    d = {}
    for line in open(path):
        m = re.match(r"(CONFIG_\w+)=(.*)", line)
        n = re.match(r"# (CONFIG_\w+) is not set", line)
        if m:
            d[m[1]] = m[2]
        elif n:
            d[n[1]] = "n"
    return d


want, got = read(sys.argv[1]), read(sys.argv[2])
bad = 0
for k, v in want.items():
    if got.get(k, "n") != v:
        fatal = k in NEEDED
        bad += fatal
        print("%s: %s wanted %s, the build has %s" % ("ERROR" if fatal else "warning", k, v, got.get(k, "n")))
sys.exit(1 if bad else 0)
