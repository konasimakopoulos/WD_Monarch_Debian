# Reference material

`wd-linux-4.9.330.patch`: everything WD changed in its Linux 4.9 for the My Cloud Home,
as a diff from upstream Linux 4.9.330 to the kernel in WD's GPL source release.  It was the
starting point of the patches in `../patches/linux`.  The `.orig` files and the `.config`
that were in WD's tree are left out.  To make it again:

```
tar xf linux-4.9.330.tar.xz          # from kernel.org
tar xf <WD GPL source>/linux-*.tar.* # WD's kernel
diff -urN linux-4.9.330 wd-kernel -x '*.orig' -x .config > wd-linux-4.9.330.patch
```

WD's U-Boot 2012.07 is not reproduced here; it is in the same GPL release (`uboot/`).  The files
that matter for booting are `common/cmd_boot.c` (`bootr`, the firmware table) and
`common/cmd_rtkgpt.c` (WD's partition layout); see `../docs/boot-chain.md`.
