<h1 align="center">Kindle Linux Chroot</h1>

<p align="center">
  <strong>Turn your Amazon Kindle into a pocket Linux computer.</strong><br>
  Run Debian, Alpine, Arch, Void or any 32-bit ARM distribution without touching the stock system.
</p>

<p align="center">
  <a href="#quick-start"><img src="https://img.shields.io/badge/Quick_Start-2ea44f?style=for-the-badge&logo=gnubash&logoColor=white" alt="Quick Start"></a>
  <a href="#supported-distros"><img src="https://img.shields.io/badge/Debian_·_Alpine_·_Arch_·_Void_·_Custom-0078d4?style=for-the-badge&logo=linux&logoColor=white" alt="Supported distros"></a>
  <a href="#requirements"><img src="https://img.shields.io/badge/Platform-Kindle_armhf-e47911?style=for-the-badge&logo=amazon&logoColor=white" alt="Kindle armhf"></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/License-MIT-yellow?style=for-the-badge" alt="MIT License"></a>
  <a href="https://github.com/Sqrilizz/kindle-linux-chroot/actions/workflows/ci.yml"><img src="https://img.shields.io/github/actions/workflow/status/Sqrilizz/kindle-linux-chroot/ci.yml?branch=main&style=for-the-badge&logo=githubactions&logoColor=white" alt="CI"></a>
</p>

<p align="center">
  <img src="docs/screenshot.jpg" width="320" alt="Debian running on a Kindle through kterm">
</p>

---

Kindle Linux Chroot is a rootfs builder and a library app for jailbroken Kindles. Build a Linux image on your computer, copy it to the Kindle, and launch a full terminal directly from the Kindle library. No KUAL, no dual-boot and no reflash: the whole system lives inside one `.ext3` image on the USB partition.

## Table of Contents

- [Features](#features)
- [Requirements](#requirements)
- [Prebuilt Images](#prebuilt-images)
- [Quick Start](#quick-start)
- [Supported Distros](#supported-distros)
- [Library App](#library-app)
- [Shell Commands](#shell-commands)
- [How It Works](#how-it-works)
- [Recovery and Diagnostics](#recovery-and-diagnostics)
- [Performance Tuning](#performance-tuning)
- [Tested Hardware](#tested-hardware)
- [Security](#security)
- [Migrating from KUAL](#migrating-from-kual)
- [Troubleshooting](#troubleshooting)
- [Development](#development)
- [Directory Structure](#directory-structure)
- [Credits](#credits)
- [License](#license)

## Features

- **Kindle library entry** powered by `sh_integration` from the Universal Hotfix, so there is no launcher menu to navigate
- **One-command rootfs builder** for Debian, Alpine, Arch Linux ARM, Void Linux and custom armhf tarballs
- **Simple lifecycle**: the image mounts when kterm opens and unmounts when it closes, including unclean exits
- **Multiple images** on one Kindle, selected from a numbered list when you launch the app
- **Built-in SSH** through dropbear on port 2222
- **Shell helpers**: `/landscape`, `/portrait`, `/rotate`, `/wifi`, `/info`, `/help`
- **Low-write defaults**: tmpfs scratch directories and `noatime` mounting to spare the Kindle's eMMC
- **Works offline on the device** for the runtime itself; Wi-Fi is only needed for package management and SSH

## Requirements

- A jailbroken Kindle with the **Universal Hotfix** installed, which provides `sh_integration` scriptlets (installed by WinterBreak by default)
- [kterm](https://github.com/bfabiszewski/kterm) at `/mnt/us/extensions/kterm` or `/mnt/us/kterm`
- A Linux host for native image builds, or Docker on macOS, Windows or any other host
- Wi-Fi on the Kindle for `apt`, `apk`, `pacman`, `xbps` and SSH

## Prebuilt Images

Every release on the [Releases page](https://github.com/Sqrilizz/kindle-linux-chroot/releases) ships ready-to-use images for Debian, Alpine, Arch Linux ARM and Void Linux, plus an app bundle and `SHA256SUMS`.

1. Download `<distro>.ext3.xz` and `SHA256SUMS` from the latest release.
2. Verify and unpack the image:

```bash
sha256sum -c SHA256SUMS --ignore-missing
xz -d debian.ext3.xz
```

3. Copy `kindle/` and the unpacked `.ext3` file to the Kindle as described in [Quick Start](#quick-start). The release app bundle contains `kindle/`, `README.md`, `LICENSE` and `CHANGELOG.md`.

Prebuilt images use the default root password (`kindle`). Build your own image if you need a different password, DNS server or image size.

## Quick Start

### 1. Build an image

Clone the repository and build a Debian image:

```bash
git clone https://github.com/Sqrilizz/kindle-linux-chroot.git
cd kindle-linux-chroot
sudo bash scripts/build_rootfs.sh --distro debian --size 1024
```

This creates `debian.ext3` in the current directory.

You can also run the builder without cloning:

```bash
curl -fsSL https://raw.githubusercontent.com/Sqrilizz/kindle-linux-chroot/main/scripts/build_rootfs.sh | sudo bash
```

Pass options after `--`:

```bash
curl -fsSL https://raw.githubusercontent.com/Sqrilizz/kindle-linux-chroot/main/scripts/build_rootfs.sh \
  | sudo bash -s -- --distro alpine --size 256
```

Without arguments the builder starts an interactive menu. Prompts are read from `/dev/tty`, so the piped one-liner still works.

Other images:

```bash
sudo bash scripts/build_rootfs.sh --distro alpine --size 256
sudo bash scripts/build_rootfs.sh --distro arch --size 2048
sudo bash scripts/build_rootfs.sh --distro void --size 1024
```

On macOS, Windows or a host without `debootstrap` and `qemu-arm-static`, use [Docker](docs/docker-build.md):

```bash
./scripts/build_docker.sh --distro debian --size 1024
```

Host dependencies for native builds:

```bash
# Ubuntu / Debian
sudo apt install debootstrap qemu-user-static binfmt-support

# Arch Linux
sudo pacman -S debootstrap qemu-user-static qemu-user-static-binfmt debian-archive-keyring
```

### 2. Copy the app and image to the Kindle

Connect the Kindle over USB and mount it. The mount point depends on your desktop; common paths are `/media/$USER/Kindle`, `/run/media/$USER/Kindle` and `~/Kindle`.

```bash
KINDLE=/media/$USER/Kindle

cp -r kindle/documents "$KINDLE/"
cp -r kindle/linuxchroot "$KINDLE/"
cp debian.ext3 "$KINDLE/"

sync
```

The resulting layout on the device:

```text
/mnt/us/documents/LinuxChroot.sh
/mnt/us/documents/LinuxChroot-Stop.sh
/mnt/us/linuxchroot/lib.sh
/mnt/us/linuxchroot/doctor.sh
/mnt/us/debian.ext3
```

### 3. Launch on the Kindle

1. Eject and disconnect the Kindle.
2. Open the library; the app is indexed as **Linux Chroot**.
3. Tap it. kterm opens, then the chroot mounts automatically.
4. Leave the shell with `exit` or close kterm; the image unmounts either way. If a session was killed hard, open **Linux Chroot Stop** to clear leftover mounts.

If several `.ext3` files are in `/mnt/us/`, the terminal asks which image to start.

### 4. Connect over SSH

```bash
# Inside the chroot on the Kindle
/ssh

# From your computer
ssh root@192.168.1.XXX -p 2222
```

The default root password is `kindle`; change it with `--password` when building or with `passwd` inside the chroot.

### Builder options

| Option | Description |
|--------|-------------|
| `--distro <name>` | `debian`, `alpine`, `arch`, `void` or `custom` |
| `--size <MB>` | Image size, 16 to 4095 MB (default depends on distro) |
| `--out <path>` | Output directory (default: current directory) |
| `--rootfs-url <url>` | Rootfs tarball URL for `custom` |
| `--rootfs-file <path>` | Local rootfs tarball for `custom` |
| `--sha256 <hash>` | Verify a downloaded or local custom tarball, or override the automatic checksum for Arch/Void |
| `--debian-release <name>` | Debian release (default: `trixie`) |
| `--alpine-release <ver>` | Alpine branch (default: `v3.22`) |
| `--dns <address>` | Nameserver written into the image |
| `--password <value>` | Root password inside the image (default: `kindle`) |
| `--yes` | Do not ask for confirmation |
| `-h, --help` | Show usage and exit |

### Resize an image

Grow or shrink an existing image without rebuilding it. The image must not be mounted.

```bash
sudo bash scripts/resize_ext3.sh -y debian.ext3 2048
```

Growing is always safe. Shrinking refuses to run when the data would not fit. Check the result with `e2fsck -f debian.ext3`.

## Supported Distros

| Distro | Release | Package manager | Build flag | Default image |
|--------|---------|-----------------|------------|---------------|
| Debian | Trixie | `apt` | `--distro debian` | 1024 MB |
| Alpine | 3.22 | `apk` | `--distro alpine` | 256 MB |
| Arch Linux ARM | Rolling | `pacman` | `--distro arch` | 2048 MB |
| Void Linux | Rolling | `xbps` | `--distro void` | 1024 MB |
| Custom | Any armhf rootfs | Depends | `--distro custom` | 1024 MB |

All five paths are built in CI.

Image sizes are containers, not rootfs sizes. Alpine's armhf base is tiny (about 3.3 MB compressed and around 7 MB unpacked); Debian is built with `--variant=minbase` and lands around 150 to 200 MB on disk. Leave room for the packages you plan to install: 256 MB is a good start for Alpine, 1024 MB for Debian and Void, and 2048 MB for Arch.

Every current Kindle is 32-bit ARM (armv7/armhf). A 64-bit `aarch64` rootfs will not run because the Kindle kernel is 32-bit only.

Custom tarballs work for Ubuntu Base, postmarketOS and other armhf rootfs images:

```bash
sudo bash scripts/build_rootfs.sh --distro custom \
  --rootfs-url https://cdimage.ubuntu.com/ubuntu-base/releases/24.04/release/ubuntu-base-24.04.2-base-armhf.tar.gz \
  --size 1024
```

If the tarball is already on disk, pass `--rootfs-file path/to/rootfs.tar.gz`. Add `--sha256 <digest>` to verify either source.

## Library App

The library entry is a scriptlet: a `.sh` file in `/mnt/us/documents` that `sh_integration` indexes like a book and runs as root. The visible title comes from the metadata header:

```sh
#!/bin/sh
# Name: Linux Chroot
# Author: sqrilizz
# Icon: data:image/png;base64,iVBORw0KGgo...
```

The icon is embedded as a data URI, the same format other scriptlets use, so the library generates the cover without extra files.

- `LinuxChroot.sh` launches kterm with `LinuxChroot.sh __run`. The image is picked inside the terminal: automatically when there is only one `.ext3` file, or from a numbered list when there are several.
- `LinuxChroot-Stop.sh` unmounts every loop-mounted chroot under `/tmp` and kills processes still using it. Use it after a killed session or when a mount is stuck.
- `lib.sh` contains the shared runtime: image discovery, mounting and unmounting, process cleanup, shell bootstrap and keyboard layout selection.
- `doctor.sh` prints a diagnostic report from kterm.
- The launcher writes `/mnt/us/linuxchroot/last-run.log`; kterm output goes to `/mnt/us/linuxchroot/kterm.log`.

There is no KUAL dependency and no `config.xml` or `menu.json`.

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

## How It Works

```text
Kindle library
     |
     v
sh_integration scriptlet  ->  kterm  ->  chroot /tmp/debian
                                            |
                                            +-- bind /dev, /dev/pts, /proc, /sys
                                            +-- debian.ext3 mounted read-write
```

The Kindle already runs Linux (kernel 4.1.15 on many models). The app mounts one extra filesystem and calls `chroot`. The chroot shares the host kernel, so the framebuffer, touchscreen and Wi-Fi are available.

The launcher tries several ways to start a shell:

1. `chroot` directly with `/bin/bash`, `/bin/ash` or `/bin/sh`.
2. The image's dynamic loader explicitly, for images the old kernel cannot resolve on its own.
3. A static busybox copied from the Kindle as a last resort.

If kterm cannot execute from `/mnt/us` because the partition is mounted `noexec`, the launcher remounts it with `exec` and falls back to a copy of kterm in `/tmp`.

## Recovery and Diagnostics

If the app fails to start, a mount is stuck, or the Kindle behaves unexpectedly, kterm is the recovery console.

Run the built-in doctor from kterm:

```bash
sh /mnt/us/linuxchroot/doctor.sh
```

It reports the kernel, CPU governor, memory and swap, zram, images, free space, loop mounts, `/dev/pts`, `/mnt/us` mount options, kterm, display, `sh_integration` registration, Wi-Fi, SSH port 2222 and the last log lines.

Clear leftover mounts and processes:

```bash
sh /mnt/us/documents/LinuxChroot-Stop.sh
```

Read the logs:

```bash
cat /mnt/us/linuxchroot/last-run.log
cat /mnt/us/linuxchroot/kterm.log
```

More troubleshooting steps are in [docs/TROUBLESHOOTING.md](docs/TROUBLESHOOTING.md).

## Performance Tuning

The Kindle has a single-core ARM CPU, slow eMMC and typically 512 MB of RAM. The defaults avoid unnecessary writes:

- `/tmp`, `/var/tmp`, `/run` and `/dev/shm` inside the chroot are tmpfs mounts, so temporary files and package builds stay in RAM and disappear on exit.
- The image is mounted with `noatime,nodiratime,commit=60`, reducing metadata writes and journal commits.
- kterm is copied to `/tmp` only when `/mnt/us` refuses execution.

Tune the runtime through environment variables:

| Variable | Default | Purpose |
|----------|---------|---------|
| `CHROOT_TMPFS_SIZE` | `64M` | Size limit of `/tmp` |
| `CHROOT_VARTMPFS_SIZE` | `32M` | Size limit of `/var/tmp` |
| `CHROOT_RUN_TMPFS_SIZE` | `16M` | Size limit of `/run` |
| `CHROOT_SHM_TMPFS_SIZE` | `32M` | Size limit of `/dev/shm` |
| `CHROOT_MOUNT_OPTIONS` | `noatime,nodiratime,commit=60` | Extra mount options for the ext3 image |
| `CHROOT_IMAGE_DIR` | `/mnt/us` | Where `.ext3` images are discovered |
| `CHROOT_MOUNT_ROOT` | `/tmp` | Where images are mounted |
| `CHROOT_KTERM_CANDIDATES` | `/mnt/us/extensions/kterm /mnt/us/kterm` | kterm lookup path |
| `CHROOT_LOG` | `/mnt/us/linuxchroot/last-run.log` | Launcher log path |

tmpfs sizes are maximums, not reservations; memory is used only by files actually written. On 256 MB models, try `CHROOT_TMPFS_SIZE=16M` and `CHROOT_SHM_TMPFS_SIZE=8M`.

For extra headroom on 512 MB devices:

- `stop framework` on the Kindle host frees about 100 MB while the chroot runs. Run the chroot first if you need the library entry, then `start framework` to bring the library back.
- `echo performance > /sys/devices/system/cpu/cpu0/cpufreq/scaling_governor` switches the CPU governor; restore the original value shown by `doctor.sh` afterwards.
- Prefer Alpine when RAM or disk space is tight.

## Tested Hardware

| Spec | Value |
|------|-------|
| Device | Amazon Kindle 10th Generation (2019) |
| SoC | NXP i.MX7 (some units ship i.MX6 SoloLite) |
| CPU | Single-core ARM Cortex-A7/A9 at 1 GHz, armv7l |
| RAM | 512 MB, about 300 MB free after KindleOS |
| Storage | 8 GB eMMC, about 6.2 GB available to the user |
| Display | 6 inch, 167 PPI, e-ink Carta |
| Wi-Fi | 2.4 GHz 802.11n |
| Kernel | Linux 4.1.15 |
| Firmware | 5.18.1.1.1, jailbroken with WinterBreak |

Only the **Kindle 10th Generation (2019)** has been physically tested. Paperwhite 3, Paperwhite 4, Paperwhite 5 and the 8th generation Basic are expected to work because they are 32-bit ARM Kindles, but they are unverified.

The 10th generation Basic and the Paperwhite 4 are different devices: the Basic has a 6 inch 167 PPI panel and 512 MB RAM, while the Paperwhite 4 has a 6 inch 300 PPI panel, a different SoC and a different keyboard layout. Older models with 256 MB RAM are supported but tight; Alpine is the realistic choice there.

## Security

- The root password inside the image defaults to `kindle`. Change it with `--password` when building or with `passwd` inside the chroot.
- `/ssh` starts dropbear on `0.0.0.0:2222` with root password login enabled. Set a real password before using untrusted networks, or only start SSH on networks you control.
- Built-in builder mirrors use HTTPS. Debian and Alpine rely on their package signatures; Arch and Void checksums are fetched automatically; custom downloads and local tarballs accept `--sha256`.
- `sh_integration` runs every `.sh` file in `/mnt/us/documents` as root when opened. Keep that folder free of scripts you do not trust.
- The builder and the launcher run as root. Read the scripts before running them.

## Migrating from KUAL

Versions before 2.0 shipped a KUAL extension. The runtime is now a library app and the old extension is no longer used.

1. Copy the new `kindle/` tree and image as described in [Quick Start](#quick-start).
2. Delete the old extension from the Kindle: `/mnt/us/extensions/LinuxChroot`.
3. Reboot once so the library is reindexed and the **Linux Chroot** entry appears.
4. The old KUAL entries disappear with the extension. KUAL itself is no longer required by this project.

Images and the chroot shell profile from 1.x keep working; only the launcher changed. Old helper scripts such as `debian.sh`, `alpine.sh` and `start-ssh*.sh` in `/mnt/us/` are not used by the library app and can be removed.

## Troubleshooting

| Problem | Solution |
|---------|----------|
| No **Linux Chroot** entry in the library | The Universal Hotfix or `sh_integration` is missing. Check with `sqlite3 /var/local/appreg.db "select name from properties where handlerId='com.notmarek.shell_integration.launcher';"`, then run `sh /mnt/us/documents/LinuxChroot.sh` from kterm |
| No `.ext3` image found | Copy the image directly to `/mnt/us/`; the file name must end with `.ext3` |
| kterm does not start | Read `/mnt/us/linuxchroot/kterm.log`, install kterm to `/mnt/us/extensions/kterm`, or point `CHROOT_KTERM_CANDIDATES` at it. `Permission denied` means `/mnt/us` is mounted `noexec`; the launcher remounts it with `exec` |
| Mount fails or image is busy | Run **Linux Chroot Stop** from the library, or `sh /mnt/us/documents/LinuxChroot-Stop.sh` from kterm |
| No internet inside | Check `/etc/resolv.conf` in the chroot, or rebuild with `--dns 1.1.1.1` |
| `Exec format error` | The launcher already tries direct chroot, an explicit loader and a static busybox. If all fail, the image is probably `aarch64` instead of 32-bit ARM |
| `Linux Chroot is already running` | A terminal is already open or a stale lock remains; run **Linux Chroot Stop** and retry |
| Out of disk space | Rebuild with a larger `--size`, or let Alpine use 256 MB instead of a larger distro |
| Rotation fails | Your model may not expose `/sys/class/graphics/fb0/rotate` |
| Kindle seems frozen | Hold the power button for 40 seconds. The chroot is only an image file and cannot break boot |

For more details, see [docs/TROUBLESHOOTING.md](docs/TROUBLESHOOTING.md) and [docs/EXAMPLES.md](docs/EXAMPLES.md).

## Development

Run the same checks as CI locally:

```bash
bash -n scripts/*.sh
for file in kindle/linuxchroot/lib.sh kindle/linuxchroot/doctor.sh kindle/documents/*.sh tests/*.sh; do
  dash -n "$file"
done
shellcheck -S warning scripts/*.sh kindle/linuxchroot/lib.sh kindle/linuxchroot/doctor.sh kindle/documents/*.sh tests/*.sh
sh tests/lib_test.sh
```

CI runs shellcheck and dash syntax checks, the library tests, smoke builds of Debian, Alpine, Arch, Void and a custom rootfs, the resize tool, and a Docker image build. Scriptlets must keep a `# Name:` line and a valid `# Icon:` path; the metadata check enforces this.

To test the builder locally:

```bash
sudo bash scripts/build_rootfs.sh --distro alpine --size 256
sudo bash scripts/build_rootfs.sh --distro debian --size 1024
```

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
│       └── doctor.sh               # self-diagnosis helper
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

## Credits

- [KUAL](https://www.mobileread.com/forums/showthread.php?t=203326) by knc1 and ixtab, replaced here by library scriptlets
- [sh_integration](https://github.com/KindleModding/sh_integration) by notmarek
- [kterm](https://github.com/bfabiszewski/kterm) by bfabiszewski
- Kindle jailbreak community at [MobileRead](https://www.mobileread.com/forums/forumdisplay.php?f=150) and [KindleModding](https://kindlemodding.org/)

## License

MIT
