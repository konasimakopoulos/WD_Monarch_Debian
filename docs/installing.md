# Installing

You need a USB stick (4 GB or more) and, to see what happens, ideally a serial console
([serial-console.md](serial-console.md)).  Nothing here writes to the SPI flash.

## 1. Try it from the stick

```
./build.sh && ./make-image.sh
sudo ./write-usb.sh /dev/sdX
```

Put the stick in the box, hold the reset button, connect the power, and keep holding it for a
few seconds.  WD's loader starts our U-Boot from the stick, which starts Debian from the stick.
The internal disk is not changed.  Log in with `ssh wd@mycloud.local` (password `wd`, then
choose a new one).

While Debian runs only from the stick, switch off with `sudo poweroff` and start again with the
button held.  A plain `reboot` would run WD's disk boot.

## 2. Install to the internal disk

```
sudo ./write-usb.sh --installer /dev/sdX
```

Type the device name, then `ERASE`.  Connect the disk you want to use to the box, put the stick
in, and start with the reset button held.  Then:

1. Debian starts from the stick, and `wd-install.service` sees the marker `install-to-disk`.
2. It deletes the marker (so it runs only once), finds the only SATA disk, and **waits 30
   seconds**: unplug the power now to stop it.
3. It erases the disk, writes the layout from [disk-layout.md](disk-layout.md), writes the
   firmware table and U-Boot (`wd-update-uboot`), makes the file systems, copies the running
   system, writes `/etc/fstab` and extlinux, and gives the copy a new machine ID and new SSH keys.
4. It powers off (about 3 minutes in the emulator).  The log is `install.log` on the stick.

Remove the stick and start the box normally, **without** the button.  WD's loader now finds our
firmware table on the disk, loads our U-Boot, and that starts Debian from `/boot`.

You can also run `sudo wd-install-disk` by hand on Debian started from the stick; it asks you to
type `ERASE`.

## 3. Updates

Set up the apt repository ([apt-repository.md](apt-repository.md)), then on the box:

```
sudo sh setup-client.sh http://nas.local:8080
sudo apt update && sudo apt upgrade
```

* A new kernel is installed next to the old ones; the kernel hook rewrites `extlinux.conf` with
  the newest as the default and the older ones in the menu.
* A new U-Boot is only unpacked.  Run `sudo wd-update-uboot` to write it to the disk (two
  slots, the old one stays until the new one is checked), or set `UBOOT_AUTO_UPDATE=yes` in
  `/etc/default/wd-monarch` to do that on every upgrade.

## Recovery

* **The disk does not start** (no table, bad checksum): WD's loader falls back to the USB
  rescue.  Keep a stick made with `write-usb.sh` (without `--installer`) and start with the
  button held.  From there you can mount the disk, fix `/boot/extlinux/extlinux.conf`, or run
  `sudo wd-update-uboot --disk /dev/sda --force`.
* **A new kernel does not start**: on the serial console choose an older entry in U-Boot's
  menu, then remove the bad kernel package.  Without a serial console start from the stick.
* **Back to WD's firmware**: WD's own recovery restores its partitions (search for "My Cloud
  Home USB recovery"); WD's code also rebuilds its 24-partition GPT when `gpt_ver` < 3 in its
  environment.  This project has not tested going back.
