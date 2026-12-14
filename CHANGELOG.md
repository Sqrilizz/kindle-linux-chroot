# Changelog

All notable changes to this project. The format follows Keep a Changelog, versions use semantic versioning.

## 2.0.1 - 2026-12-14

### Added

- Prebuilt rootfs images for Debian, Alpine, Arch and Void in GitHub Releases, compressed with xz and published with `SHA256SUMS`
- Release workflow that builds, verifies and publishes images and an app bundle on version tags
- Automatic checksum verification for Arch and Void downloads and `--sha256` verification for local custom tarballs
- HTTPS for all built-in builder mirrors and validation for `--dns` and custom rootfs URLs

### Fixed

- Shell helpers (`/landscape`, `/portrait`, `/rotate`, `/help`, `/info`, `/wifi`, `/ssh`) are now executable scripts instead of invalid slash-named shell functions, so they work in bash, dash and busybox
- Alpine image builds no longer capture the download message as part of the `apk.static` path
- Custom image builds create `/usr/bin` before installing QEMU
- Session locking is atomic, detects stale locks and the launcher refuses to open kterm while another session is running
- Docker builder allocates a TTY for interactive builds
- CI pins Ubuntu 24.04 runners so `qemu-user-static` is available and verifies helper scripts inside built images

## 2.0.0 - 2026-12-11

### Added

- Library app built on `sh_integration` scriptlets, so Linux starts from the Kindle library without KUAL
- `LinuxChroot-Stop.sh` recovery entry that unmounts every loop-mounted chroot under `/tmp`
- Shared runtime in `kindle/linuxchroot/lib.sh` with image discovery, mount and unmount, process cleanup and shell bootstrap
- Shell bootstrap chain: direct shell, explicit dynamic loader, static busybox copied from the Kindle
- Automatic unmount when the terminal session ends
- Image picker inside the terminal when several `.ext3` files are present
- `--dns`, `--password`, `--sha256` and `--yes` builder options
- `tests/lib_test.sh` and a library test job in CI
- Arch and custom smoke builds in CI
- `kindle/linuxchroot/doctor.sh` self-diagnosis helper for images, mounts, kterm, registration, network and SSH
- `CHANGELOG.md`

### Changed

- `/tmp`, `/var/tmp`, `/run` and `/dev/shm` inside the chroot are tmpfs mounts, and the image uses `noatime,nodiratime,commit=60`, which reduces eMMC writes and speeds up package work
- Tmpfs sizes and mount options are configurable through environment variables
- Debian images are built with `--variant=minbase` and the apt lists are removed, which cuts the image size
- Alpine bootstrap installs `alpine-keys` first and verifies the base system against them on the second pass
- Argument validation happens before the image file is created
- The builder reports missing free space, validates size bounds, and removes partial images on failure
- The resize tool accepts filesystems that `e2fsck` repaired and supports `-y`
- Docker wrapper forwards every builder option and restores image ownership
- Documentation rewritten around the library app and current options

### Fixed

- Closing kterm now unmounts the image even when the shell did not exit cleanly, and cleanup is skipped while another session is running
- The launcher remounts `/mnt/us` without `noexec` and falls back to a copy of kterm in `/tmp`, which fixes `Permission denied` on firmware that mounts the USB partition non-executable
- `/ssh` verifies dropbear after installation and returns an error instead of calling itself again
- Mount detection compares the exact mount point from `/proc/mounts` instead of grepping `mount` output
- The piped `curl ... | sudo bash` installer reads prompts from `/dev/tty`
- README no longer conflates the Kindle 10th generation with the Paperwhite 4, Alpine sizes are consistent (3.3 MB tarball, about 7 MB unpacked), and the PocketMine example installs PHP first
- kterm `-e` splits its argument on spaces and ignores quotes, so the app now passes a fixed unquoted command and selects the image inside the terminal
- Scriptlet icons are embedded as base64 data URIs, the format the library extractor handles reliably
- The launcher discovers `DISPLAY`, `XAUTHORITY` and the session bus address from the running framework, starts kterm in the foreground and records its output in `/mnt/us/linuxchroot/kterm.log`
- The terminal holds a lock so a second launch cannot stack sessions
- The launcher writes `/mnt/us/linuxchroot/last-run.log` with every start attempt
- Rootfs builds no longer require `curl` when only `wget` is available
- Alpine and Void builds no longer fail on missing binfmt handlers without a clear message
- The resize tool no longer aborts on a filesystem that `e2fsck -p` fixed
- Images and mounts are cleaned up when a build fails
- The launcher survives the old kernel refusing to resolve the interpreter for `chroot`

### Removed

- KUAL extension: `config.xml`, `menu.json`, `generate_menu.sh`, `shell.sh`, `stop.sh`
- `scripts/start-ssh.sh`, SSH now starts from inside the chroot with `/ssh`

## 1.0.0

- Initial release: KUAL extension, rootfs builder for Debian and Alpine, image resize tool and Docker wrapper.
