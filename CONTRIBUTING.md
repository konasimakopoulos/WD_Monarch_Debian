# Contributing

* Test changes to the boot path in the emulator first (`test/emulator/test-install.sh`,
  `test/apt-test.sh`), then on a box with a serial console and a rescue stick at hand.
* Patches for Linux and U-Boot go into `patches/`, made with `git format-patch` from the trees
  in `work/` (see [docs/patches.md](docs/patches.md)), one change per patch, with a commit
  message that says why.
* Never add code that writes to the SPI flash, and never put a file named `wd_uboot.bin` into
  an image: WD's rescue code runs it as a flash writer.
* Shell scripts: bash with `set -euo pipefail`, checked with `bash -n` (and `shellcheck` if you
  have it).
