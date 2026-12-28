# Documentation

| Document | What it covers |
|---|---|
| [hardware.md](hardware.md) | The WD My Cloud Home (Monarch): SoC, memory map, what works |
| [boot-chain.md](boot-chain.md) | How WD's boot loader starts: SPI flash, USB rescue, disk boot, A/B selection |
| [firmware-table.md](firmware-table.md) | The `VERONA__` firmware table at disk byte 0x4400, byte by byte |
| [disk-layout.md](disk-layout.md) | WD's 24 partitions and the layout this project uses |
| [building.md](building.md) | Building Linux, U-Boot, the packages and the USB image |
| [installing.md](installing.md) | The USB stick, the disk installer, the first start, recovery |
| [apt-repository.md](apt-repository.md) | Making the apt repository and serving it (TrueNAS SCALE, any web server) |
| [patches.md](patches.md) | What each patch does, and how to move them to a new Linux or U-Boot |
| [emulator.md](emulator.md) | Testing without the box: QEMU with WD's real second-stage U-Boot |
| [serial-console.md](serial-console.md) | The serial port, and the commands that are safe at WD's prompts |
