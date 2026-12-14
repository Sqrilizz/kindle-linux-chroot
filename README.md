<h1 align="center">Kindle Linux Chroot</h1>

<p align="center">
  <strong>Turn your Amazon Kindle into a pocket Linux computer.</strong><br>
  Run Debian, Alpine, Arch, Void or any ARM distro without touching the stock system.
</p>

<p align="center">
  <a href="#quick-start"><img src="https://img.shields.io/badge/get_started-blue?style=for-the-badge" alt="Get Started"></a>
  <a href="#supported-distros"><img src="https://img.shields.io/badge/distros-4-green?style=for-the-badge" alt="Distros"></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-yellow?style=for-the-badge" alt="License"></a>
  <a href="https://github.com/Sqrilizz/kindle-linux-chroot/actions/workflows/ci.yml"><img src="https://github.com/Sqrilizz/kindle-linux-chroot/actions/workflows/ci.yml/badge.svg" alt="CI"></a>
</p>

<p align="center">
  <img src="docs/screenshot.jpg" width="320" alt="Debian running on Kindle via kterm">
</p>

---

## Overview

A rootfs builder plus a library app for jailbroken Kindles. The app appears in your Kindle library like a book, opens a terminal, and drops you into a chroot without KUAL. The stock Kindle system stays untouched: everything lives inside a single `.ext3` image on the USB partition.

No dual-boot. No reflash. No KUAL. Just Linux on e-ink.

### Table of Contents

- [Features](#features)
- [Requirements](#requirements)
- [Migrating from KUAL](#migrating-from-kual)
- [Quick Start](#quick-start)
- [Library App](#library-app)
- [Shell Commands](#shell-commands)
- [Supported Distros](#supported-distros)
- [How it Works](#how-it-works)
- [Performance](#performance)
- [Tested Hardware](#tested-hardware)
- [Security](#security)
- [Troubleshooting](#troubleshooting)
- [Directory Structure](#directory-structure)
- [Contributing](#contributing)
- [Changelog](CHANGELOG.md)

## Features

- Library entry instead of a launcher menu, powered by `sh_integration` from the Universal Hotfix
- One-command rootfs builder for Debian, Alpine, Arch, Void and custom armhf tarballs
- Automatic mount, automatic unmount when the terminal closes
- Multiple images supported, picked inside the terminal on start
- Built-in SSH server inside the chroot on port 2222
- Shell helpers: `/landscape`, `/portrait`, `/rotate`, `/ssh`, `/wifi`, `/info`, `/help`
- Works on any jailbroken Kindle with 32-bit ARM support and kterm installed

## Requirements

- A jailbroken Kindle with the **Universal Hotfix** installed, which provides `sh_integration` (scriptlets). WinterBreak installs it by default.
- [kterm](https://github.com/bfabiszewski/kterm) installed at `/mnt/us/extensions/kterm` or `/mnt/us/kterm`
- A Linux host, or any host with Docker, for building the image
- Wi-Fi on the Kindle for SSH and package downloads

The old KUAL extension is gone. If you used an earlier version, delete `/mnt/us/extensions/LinuxChroot` after deploying the library app.

## Migrating from KUAL

Versions before 2.0 shipped a KUAL extension. The runtime is now a library app and the KUAL folder is dead weight.

1. Copy the new `kindle/` tree and the image as described in Quick Start.
2. Delete the old extension from the Kindle: `/mnt/us/extensions/LinuxChroot`.
3. Reboot once so the library is reindexed and the **Linux Chroot** entry appears.
4. The old entries **Linux Chroot** and **Stop Chroot** inside KUAL disappear with the extension. The KUAL app itself is not required by this project anymore.

Images and the chroot shell profile from 1.x keep working, only the launcher changed. Old helper scripts such as `debian.sh`, `alpine.sh` and `start-ssh*.sh` in `/mnt/us/` are not used by the library app and can be removed.

## Quick Start

### Step 1: Build the rootfs image

Clone the repository, or run the builder directly:

```bash
git clone https://github.com/Sqrilizz/kindle-linux-chroot.git
cd kindle-linux-chroot
sudo bash scripts/build_rootfs.sh --distro debian --size 1024
```

**One-liner, no clone needed:**

```bash
curl -fsSL https://raw.githubusercontent.com/Sqrilizz/kindle-linux-chroot/main/scripts/build_rootfs.sh | sudo bash
```

With arguments:

```bash
curl -fsSL https://raw.githubusercontent.com/Sqrilizz/kindle-linux-chroot/main/scripts/build_rootfs.sh | sudo bash -s -- --distro debian --size 1024
```

Interactive prompts read from `/dev/tty`, not stdin, so the piped one-liner still lets you pick the distro and size. The builder is interactive when called without arguments:

```bash
sudo bash scripts/build_rootfs.sh
```

This produces `debian.ext3` in the current directory.

Host dependencies:

```bash
# Arch Linux
sudo pacman -S debootstrap qemu-user-static qemu-user-static-binfmt debian-archive-keyring

# Ubuntu / Debian
sudo apt install debootstrap qemu-user-static binfmt-support

# macOS or Windows
# Use docs/docker-build.md
```

Builder options:

| Option | Meaning |
|--------|---------|
| `--distro <name>` | `debian`, `alpine`, `arch`, `void` or `custom` |
| `--size <MB>` | Image size, 16 to 4095 MB |
| `--out <path>` | Output directory |
| `--rootfs-url <url>` | Rootfs tarball URL for `custom` |
| `--rootfs-file <path>` | Local rootfs tarball for `custom` |
| `--sha256 <hash>` | Verify a downloaded arch, void or custom tarball |
| `--debian-release <name>` | Debian release, default `trixie` |
| `--alpine-release <ver>` | Alpine branch, default `v3.22` |
| `--dns <address>` | Nameserver written into the image |
| `--password <value>` | Root password, default `kindle` |
| `--yes` | Do not ask for confirmation |
| `-h, --help` | Show usage and exit |

Resize an existing image later without rebuilding:

```bash
sudo bash scripts/resize_ext3.sh -y debian.ext3 2048
```

### Step 2: Deploy to the Kindle

Connect the Kindle over USB and copy the library app and the image. Adjust `KINDLE` to your mount point, Linux distributions use `/media/$USER/Kindle`, `/run/media/$USER/Kindle` or `~/Kindle` depending on the desktop.

```bash
KINDLE=/media/$USER/Kindle

cp -r kindle/* "$KINDLE/"
cp debian.ext3 "$KINDLE/"

sync
```

The resulting layout on the device:

```text
/mnt/us/documents/LinuxChroot.sh
/mnt/us/documents/LinuxChroot-Stop.sh
/mnt/us/linuxchroot/lib.sh
/mnt/us/linuxchroot/doctor.sh
/mnt/us/linuxchroot/icon.png
/mnt/us/linuxchroot/stop.png
/mnt/us/debian.ext3
```

### Step 3: Launch on the Kindle

1. Eject and disconnect the Kindle
2. Open the library, the app is indexed as **Linux Chroot**
3. Tap it. kterm opens and the chroot mounts automatically
4. Leave the shell with `exit` or Ctrl-D, the image unmounts on exit

If several `.ext3` images are present, the terminal asks which one to start.

### Step 4: SSH from your PC

```bash
# On the Kindle, inside the chroot:
/ssh

# On your PC:
ssh root@192.168.1.XXX -p 2222
```

## Library App

The Kindle library entry is a scriptlet: a `.sh` file in `/mnt/us/documents` that `sh_integration` indexes as a book and runs as root. The file name does not matter, the visible name comes from its metadata:

```sh
#!/bin/sh
# Name: Linux Chroot
# Author: sqrilizz
# Icon: data:image/png;base64,iVBORw0KGgo...
```

The icon is embedded as a data URI, the same format the other scriptlets on the device use, so the library can generate the cover without extra files. The launcher writes `/mnt/us/linuxchroot/last-run.log` on every start, which is the first place to look when something fails.

`LinuxChroot.sh` starts kterm with `LinuxChroot.sh __run`. The image is chosen inside the terminal: automatically when only one `.ext3` file exists, with a numbered list otherwise. `LinuxChroot-Stop.sh` force-unmounts every chroot mounted from a loop image under `/tmp`, which is the recovery path if a terminal was killed.

The shared logic lives in `/mnt/us/linuxchroot/lib.sh`: image discovery, mount and unmount, process cleanup, shell bootstrap and keyboard layout selection. There is no KUAL dependency and no `config.xml` or `menu.json`.

## Shell Commands

Inside the chroot:

| Command | Description |
|---------|-------------|
| `exit` | Leave the chroot and unmount the image |
| `/help` | List the built-in commands |
| `/ssh` | Install and start dropbear on port 2222 |
| `/wifi` | Show the Wi-Fi address |
| `/info` | Memory, disk and kernel information |
| `/landscape` | Rotate to landscape |
| `/portrait` | Rotate to portrait |
| `/rotate` | Toggle rotation |

## Supported Distros

| Distro | Status | Package manager | Build flag | Default image |
|--------|--------|-----------------|------------|---------------|
| Debian Trixie | Tested in CI | `apt` | `--distro debian` | 1024 MB |
| Alpine 3.22 | Tested in CI | `apk` | `--distro alpine` | 256 MB |
| Arch Linux ARM | Tested in CI | `pacman` | `--distro arch` | 2048 MB |
| Void Linux | Tested in CI | `xbps` | `--distro void` | 1024 MB |
| Custom armhf tarball | Supported | depends | `--distro custom` | 1024 MB |

Alpine is tiny: the armhf minirootfs is about 3.3 MB compressed and around 7 MB unpacked. Debian is built with `--variant=minbase` and lands around 150 to 200 MB on disk. The image size is the container, not the rootfs size, so 256 MB for Alpine and 1024 MB for Debian leave room for packages.

Any 32-bit ARM rootfs works: armv7, armv6 and armv5 are all 32-bit, but hard-float (`armhf`) images require a VFP-capable CPU. Every Kindle is armv7, so `armhf` is the right target. A 64-bit `aarch64` rootfs will not run, the Kindle kernel is 32-bit only.

Void, Ubuntu Base and postmarketOS images work through the custom path:

```bash
sudo bash scripts/build_rootfs.sh --distro custom \
    --rootfs-url https://cdimage.ubuntu.com/ubuntu-base/releases/24.04/release/ubuntu-base-24.04.2-base-armhf.tar.gz \
    --size 1024
```

## How it Works

```text
Kindle library
     |
     v
sh_integration scriptlet  ->  kterm  ->  chroot /tmp/debian
                                            |
                                            +-- bind /dev, /dev/pts, /proc, /sys
                                            +-- debian.ext3 mounted read-write
```

The Kindle already runs Linux (kernel 4.1.15 on most models). The app mounts one more filesystem and calls `chroot`. The chroot shares the host kernel, so Wi-Fi, touchscreen and the framebuffer are available.

The launcher tries the obvious shell first, then the dynamic loader explicitly, then a static busybox copied from the Kindle. This covers images whose interpreter the old kernel refuses to resolve when starting `chroot` directly.

## Performance

The Kindle has a single-core ARM CPU, slow eMMC and 512 MB of RAM, so the runtime avoids unnecessary writes:

- `/tmp`, `/var/tmp`, `/run` and `/dev/shm` inside the chroot are tmpfs mounts, not directories on the image. Package builds and temporary files stay in RAM and disappear on exit.
- The image is mounted with `noatime,nodiratime,commit=60`, which cuts metadata writes and journal commits.
- The launcher only copies kterm when the USB partition refuses execution.

Every size and flag can be tuned from the scriptlet environment before launching, or by exporting the variable in kterm before running the app manually:

| Variable | Default | Purpose |
|----------|---------|---------|
| `CHROOT_TMPFS_SIZE` | `64M` | Size limit of `/tmp` |
| `CHROOT_VARTMPFS_SIZE` | `32M` | Size limit of `/var/tmp` |
| `CHROOT_RUN_TMPFS_SIZE` | `16M` | Size limit of `/run` |
| `CHROOT_SHM_TMPFS_SIZE` | `32M` | Size limit of `/dev/shm` |
| `CHROOT_MOUNT_OPTIONS` | `noatime,nodiratime,commit=60` | Extra mount options for the ext3 image |

tmpfs limits are maximums, not reservations: memory is used only by files actually written. On 256 MB models set `CHROOT_TMPFS_SIZE=16M` and `CHROOT_SHM_TMPFS_SIZE=8M`.

Extra headroom on 512 MB devices:

- `stop framework` on the Kindle host frees about 100 MB while the chroot runs; `start framework` brings the library back. Run the chroot first if you need the library entry.
- `echo performance > /sys/devices/system/cpu/cpu0/cpufreq/scaling_governor` switches the CPU governor; restore the previous value from `doctor.sh` afterwards.
- Prefer Alpine when RAM or disk space is tight.

`sh /mnt/us/linuxchroot/doctor.sh` reports the governor, memory, swap and zram availability.

## Tested Hardware

| Spec | Value |
|------|-------|
| Device | Amazon Kindle 10th Generation (2019) |
| SoC | NXP i.MX7 (some units ship i.MX6 SoloLite) |
| CPU | Single-core ARM Cortex-A7/A9 at 1 GHz, armv7l |
| RAM | 512 MB, about 300 MB free after KindleOS |
| Storage | 8 GB eMMC, about 6.2 GB for user files |
| Display | 6 inch, 167 PPI, e-ink Carta |
| Wi-Fi | 2.4 GHz 802.11n |
| Kernel | Linux 4.1.15 |
| Firmware | 5.18.1.1.1, jailbroken with WinterBreak |

Only the **Kindle 10th Generation (2019)** was physically tested. Paperwhite 3, Paperwhite 4, Paperwhite 5 and the 8th generation Basic are expected to work because they are 32-bit ARM Kindles, but they are unverified.

The 10th generation Basic and the Paperwhite 4 are different devices and should not be conflated: the Basic has a 6 inch 167 PPI panel with 512 MB RAM, while the Paperwhite 4 has a 6 inch 300 PPI panel, a different SoC and a different keyboard layout. Older models with 256 MB RAM are supported but tight; Alpine or a minimal Debian image is the realistic choice there.

## Security

- The root password inside the image defaults to `kindle`. Change it with `--password` or inside the chroot.
- `/ssh` starts dropbear on `0.0.0.0:2222` with root password login enabled. Use a real password before joining untrusted networks, or only start SSH on networks you control.
- No image is verified for Debian or Alpine beyond the distribution's own package signatures. Arch, Void and custom downloads accept `--sha256`.
- `sh_integration` runs every `.sh` file in `/mnt/us/documents` as root when it is opened. Keep that folder free of scripts you do not trust.
- The builder and the launcher both run as root. Read the scripts before running them.

## Troubleshooting

| Problem | Solution |
|---------|----------|
| No **Linux Chroot** entry in the library | The Universal Hotfix or `sh_integration` is missing. Check with `sqlite3 /var/local/appreg.db "select name from properties where handlerId='com.notmarek.shell_integration.launcher';"`, then run `sh /mnt/us/documents/LinuxChroot.sh` from kterm |
| No `.ext3` image found | Copy the image to `/mnt/us/`, the name must end with `.ext3` |
| kterm does not start | Read `/mnt/us/linuxchroot/kterm.log`, install kterm to `/mnt/us/extensions/kterm`, or point `CHROOT_KTERM_CANDIDATES` at it. `Permission denied` means `/mnt/us` was mounted noexec, the launcher remounts it with exec |
| Mount fails | Rebuild the image, or run the **Linux Chroot Stop** entry to clear a stale mount |
| No internet inside | Check `/etc/resolv.conf` in the chroot, rebuild with `--dns` |
| `Exec format error` | Handled by the launcher, report the model and image if it still happens |
| `Linux Chroot is already running` | A terminal is already open or the lock is stale, run **Linux Chroot Stop** and retry |
| Out of disk space | Rebuild with a larger `--size` |
| Rotation fails | Your model may not expose `/sys/class/graphics/fb0/rotate` |

More in [docs/TROUBLESHOOTING.md](docs/TROUBLESHOOTING.md). For a full self-check, run this in kterm:

```bash
sh /mnt/us/linuxchroot/doctor.sh
```

It prints the kernel, memory and swap, images, free space, loop mounts, `/dev/pts`, kterm, the `sh_integration` registration, Wi-Fi, whether SSH is listening and the last log lines.

## Directory Structure

```text
kindle-linux-chroot/
├── CHANGELOG.md
├── Dockerfile
├── kindle/                         # copy to /mnt/us/
│   ├── documents/
│   │   ├── LinuxChroot.sh          # library app
│   │   └── LinuxChroot-Stop.sh     # recovery entry
│   └── linuxchroot/
│       ├── lib.sh                  # shared runtime
│       ├── doctor.sh               # self-diagnosis helper
│       ├── icon.png
│       └── stop.png
├── scripts/
│   ├── build_rootfs.sh             # Debian, Alpine, Arch, Void, custom
│   ├── resize_ext3.sh              # grow or shrink an image
│   ├── build_docker.sh             # run the builder in Docker
│   └── docker_entrypoint.sh
├── tests/
│   └── lib_test.sh
├── docs/
│   ├── EXAMPLES.md
│   ├── TROUBLESHOOTING.md
│   ├── docker-build.md
│   └── screenshot.jpg
└── .github/workflows/ci.yml
```

## Contributing

```bash
shellcheck -S warning scripts/*.sh kindle/linuxchroot/lib.sh kindle/documents/*.sh tests/*.sh
sh tests/lib_test.sh
```

CI runs shellcheck and dash syntax checks, the library tests, smoke builds of Debian, Alpine, Arch, Void and a custom rootfs, the resize tool, and a Docker image build. Scriptlets must keep `# Name:` and a valid `# Icon:` path, the metadata check enforces it.

## Credits

- [KUAL](https://www.mobileread.com/forums/showthread.php?t=203326) by knc1 and ixtab, replaced here by library scriptlets
- [sh_integration](https://github.com/KindleModding/sh_integration) by notmarek
- [kterm](https://github.com/bfabiszewski/kterm) by bfabiszewski
- Kindle jailbreak community at [MobileRead](https://www.mobileread.com/forums/forumdisplay.php?f=150) and [KindleModding](https://kindlemodding.org/)

## License

MIT
