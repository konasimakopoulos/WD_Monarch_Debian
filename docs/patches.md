# The patches

The patches add the Realtek RTD1295 and the WD My Cloud Home to unmodified Linux and U-Boot.
They were written from WD's GPL sources (Linux 4.9 and U-Boot 2012.07 for the My Cloud Home),
leaving out the Android parts.  Apply them with `git am` (that is what `build.sh` does).

## Linux (`patches/linux/7.4`, made on 7.3.9, also applies to 7.4 unchanged)

| Patch | What it does |
|---|---|
| 0001 RBUS sync and SMP | the dummy register write after a DSB that the RBUS needs, in `wmb()`/`writel()`; the `rtk-spin-table` CPU enable method (the stock firmware has no PSCI) |
| 0002 irqchip | the RTD129x interrupt multiplexer (the UART, GPIO, watchdog… interrupts) |
| 0003 clk | the RTD1295 clock gates and resets |
| 0004 SATA | AHCI glue and the SATA PHY |
| 0005 PWM, thermal, watchdog | the LED's PWM, the temperature sensor; the watchdog does the reboot (no PSCI) |
| 0006 USB | power-up of the USB block, WD's PHY tuning, a fix of the first USB3 PHY parameter address |
| 0007 Ethernet | the RTD1295 Gigabit MAC driver |
| 0008 GPIO | do not claim the interrupt registers that the GPIO blocks share |
| 0009 device tree | `rtd1295-wd-monarch.dts` |
| 0010 Image offset | `CONFIG_RTD129X_IMAGE_IN_PLACE`: a non-zero `text_offset`, so WD's old `booti` can start the kernel directly (see [boot-chain.md](boot-chain.md)) |
| 0011 USB PHY fix | port number check off by one (crash on a controller with more ports than PHYs) |
| 0012 SATA PHY fix | the register offsets were counted from the wrong base; the link never came up on hardware |

Kernel options: `config/linux-wd-monarch.config` is merged with arm64 `defconfig`.
`scripts/check-config.py` stops the build if one of the essential options is lost.

## U-Boot (`patches/u-boot/2026.10`)

| Patch | What it does |
|---|---|
| 0001 drivers | clocks, resets, GPIO, PWM, watchdog reset, SATA (AHCI), USB 3.0 host, Gigabit Ethernet |
| 0002 SoC | `ARCH_RTD129X`: U-Boot runs at 0x03000000 in the place of a Linux image, with the Linux device tree |
| 0003 board | `wd_monarch_defconfig`, MAC address and serial number from WD's environment copy, LED, reset button, `boot_targets=usb scsi dhcp` |

## Moving to a new version

`build.sh` uses the folder of the same series (Linux: major.minor, U-Boot: the release), or else
the newest older one.  When a patch no longer applies, the build stops and names it.  Then:

```
cd work/linux-7.5            # the sources are a git repository, the patches before the failing one are applied
git am --show-current-patch=diff
# fix the code, then
git add -A && git am --continue
# apply the remaining patches with git am, build and test (emulator, then the box), then
git format-patch -o ../../patches/linux/7.5 HEAD~12
```

Commit the new folder.  Keep the old one while boxes still use the old series.

Changes worth watching in new kernels: the arm64 `Image` header (patch 0010), the AHCI platform
API (0004), the PHY framework (0004, 0006), phylink/phylib (0007) and `merge_config.sh`.
