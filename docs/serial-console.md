# Serial console

The box has a 3.3 V UART on the board, 115200 baud, 8N1.  Use a 3.3 V USB serial adapter (not
5 V, not RS-232), and connect GND, adapter RX to box TX, adapter TX to box RX.  Photos of the
header are in part 1 of the loetzimmer.de series ("Debian on WD My Cloud Home single bay").
Everything works without a console too; it just shows what happens.

On the PC (CachyOS/Arch, as an example): `picocom -b 115200 /dev/ttyUSB0` (or `screen`, `minicom`).

## WD's prompt `Realtek>` (stage 1)

Press a key early after power on to stop it.

| Command | Effect |
|---|---|
| `go ru` | USB rescue, the same as holding the reset button: loads our U-Boot from the stick |
| `printenv` | shows WD's environment (`cbr`, `gpt_ver`, `ethaddr`, …) |

Avoid `bootr` and `env save`/`saveenv` while testing: `bootr` can write the environment, write
`bootConfig`, and with `gpt_ver` < 3 even write a new GPT to the disk.

## Our U-Boot (stage 3)

Press a key during the autoboot countdown.

| Command | Effect |
|---|---|
| `boot` | normal start (usb, then scsi, then dhcp) |
| `bootflow scan -l` | lists what it can boot |
| `scsi scan`, `usb start` | look for disks |
| `printenv` | the environment (not saved anywhere) |

The extlinux menu lists every installed kernel; type its number to start an older one.

## Linux

Kernel messages and a login prompt appear on `ttyS0`.
