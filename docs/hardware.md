# Hardware

The WD My Cloud Home (single bay, code name **Monarch**, model WDBVXC) is built around a
Realtek **RTD1295** SoC.

| Part | Details |
|---|---|
| CPU | 4× ARM Cortex-A53, arm64, at the speed WD's boot loader sets (no frequency scaling) |
| RAM | 1 GiB DDR4 |
| Boot flash | SPI NOR with WD's 32-bit U-Boot 2012.07 and a prebuilt 64-bit U-Boot 2015.07 |
| eMMC | none |
| Disk | one 3.5" SATA disk, connected to the SoC's AHCI controller (SATA II on the tested disk) |
| USB | one USB 3.0 port (DWC3), used for the rescue stick |
| Network | RTD1295 Gigabit Ethernet MAC (`r8169`-like, own driver) with internal PHY |
| LED | front LED on a PWM output |
| Button | reset button on a GPIO, read by WD's boot loader at power on |
| Serial | 115200 8N1, 3.3 V, on the board (see [serial-console.md](serial-console.md)) |

## Memory map used during boot

| Address | Content |
|---|---|
| 0x00000000–0x0001efff | WD's boot code and data: must not be overwritten |
| 0x0001f000 | RPC area of the audio CPU (reserved in the device tree) |
| 0x00021000 | WD's 64-bit second-stage U-Boot |
| 0x01b00000 | audio firmware (WD's Android system only) |
| 0x01f00000 | device tree for the "kernel" |
| 0x02200000 | "rootfs" (initrd) |
| 0x03000000 | the "kernel": in this project, our U-Boot |
| 0x10000000 | copy of WD's environment, with `ethaddr` and the serial number |
| 0x10100000 | TEE area (reserved, `no-map`) |

## State of the drivers (Linux)

| Function | State |
|---|---|
| 4 CPUs (spin table SMP) | works |
| Serial console | works |
| SATA (AHCI + Realtek PHY) | works, 3.0 Gbps tested on hardware |
| USB 3.0 / 2.0 | works (rescue stick, root on USB) |
| Ethernet | works (DHCP, IPv6); gigabit speed not yet confirmed (tested at 100 Mbit/s) |
| Watchdog, reboot, RTC | work |
| Temperature sensor, LED (PWM) | drivers load; values not checked |
| Reset button | GPIO input |
| CPU frequency/voltage scaling, suspend, video, audio, HDMI | not ported |
| SPI flash | deliberately not accessible |

Heavy disk use (long I/O load) has not been tested yet.
