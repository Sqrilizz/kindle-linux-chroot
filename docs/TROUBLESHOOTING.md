# Troubleshooting

## Start here: the doctor

From kterm, run:

```bash
sh /mnt/us/linuxchroot/doctor.sh
```

It checks the kernel, memory and swap, images, free space, loop mounts, `/dev/pts`, kterm, the `sh_integration` registration, Wi-Fi, whether port 2222 is listening, and prints the last launcher and kterm log lines.

## The library has no Linux Chroot entry

The entry is a scriptlet, which needs `sh_integration` from the Universal Hotfix. Without it the file is just an unrecognised document.

Check from kterm:

```bash
sqlite3 /var/local/appreg.db "select name from properties where handlerId='com.notmarek.shell_integration.launcher';"
sh /mnt/us/documents/LinuxChroot.sh
```

The query must print the launcher properties. If it is empty, install or reinstall the hotfix for your firmware, then reboot so the library is reindexed. Running the script manually proves that the app itself works.

## kterm does not open

The launcher looks for `/mnt/us/extensions/kterm/bin/kterm` and `/mnt/us/kterm/bin/kterm`. Install kterm or point it elsewhere:

```bash
CHROOT_KTERM_CANDIDATES="/mnt/us/extensions/kterm" sh /mnt/us/documents/LinuxChroot.sh
```

`kterm: Permission denied` means `/mnt/us` is mounted with `noexec`. The launcher remounts it with `exec` and, if that fails, runs a copy of kterm from `/tmp`. `doctor.sh` prints the current `/mnt/us` mount options.

If kterm opens and closes immediately, read the launcher and kterm logs first:

```bash
cat /mnt/us/linuxchroot/last-run.log
cat /mnt/us/linuxchroot/kterm.log
```

`last-run.log` records every start attempt, the chosen image, the shell that was used and the unmount result. `kterm.log` holds anything kterm printed, including GTK and display errors. Running the app from kterm shows the same errors on screen:

```bash
sh /mnt/us/documents/LinuxChroot.sh
```

## No .ext3 image found

The image must sit directly in `/mnt/us/` and end with `.ext3`. Build one with `scripts/build_rootfs.sh`, copy it over USB, eject safely.

## Mount fails or the image is busy

Open **Linux Chroot Stop** in the library. It unmounts every loop-mounted chroot under `/tmp` and kills processes still using it. From kterm the same cleanup is:

```bash
sh /mnt/us/documents/LinuxChroot-Stop.sh
```

## Exec format error

The launcher already handles it: direct `chroot`, then an explicit dynamic loader, then a static busybox copied from the Kindle. If all three fail, the image is likely `aarch64` instead of 32-bit ARM. Check with:

```bash
file /mnt/us/debian.ext3
```

An `armhf`, `armv7` or `armel` rootfs is required.

## No internet inside the chroot

```bash
cat /etc/resolv.conf
echo "nameserver 1.1.1.1" > /etc/resolv.conf
```

To bake a nameserver into the image, rebuild with `--dns 1.1.1.1`.

## apt-get or apk hangs

The Kindle Wi-Fi may have dropped. Reconnect, then retry. Large operations on the internal eMMC are slow by design.

## Out of disk space

Rebuild with a larger image, for example `--size 2048`. Arch needs at least 2048 MB. The image file cannot exceed 4095 MB on the FAT partition.

## Resizing an existing image

```bash
sudo bash scripts/resize_ext3.sh -y debian.ext3 2048
```

The image must not be mounted. Growing is safe. Shrinking refuses to run when the data would not fit.

## Rotation fails

Some models do not expose `/sys/class/graphics/fb0/rotate`. `/landscape`, `/portrait` and `/rotate` simply report a failure there.

## Kindle seems frozen

Hold the power button for 40 seconds. A chroot cannot break the stock system on boot, the image is only a file on the USB partition.

## Freeing RAM

KindleOS takes about 200 MB. Stopping the framework frees more but kills the GUI:

```bash
stop framework
# later
start framework
```

## OTA updates

A firmware update can remove the jailbreak. If OTA blocking matters, keep the standard jailbreak OTA blockers installed and use airplane mode while you do not need Wi-Fi.
