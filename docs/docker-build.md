# Building with Docker

Use this on hosts that cannot run `build_rootfs.sh` natively: macOS, Windows, or Linux distributions without debootstrap and qemu packages.

## Requirements

- Docker with privileged container support
- About 2 GB of free disk space per image

## Quick start

```bash
git clone https://github.com/Sqrilizz/kindle-linux-chroot.git
cd kindle-linux-chroot

./scripts/build_docker.sh --distro debian --size 1024
./scripts/build_docker.sh --distro alpine --size 256
./scripts/build_docker.sh --distro arch --size 2048
./scripts/build_docker.sh --distro void --size 1024
```

Every option of `scripts/build_rootfs.sh` is forwarded unchanged, including `--dns`, `--password`, `--sha256` and `--yes`.

Without arguments the interactive builder runs:

```bash
./scripts/build_docker.sh
```

The interactive prompts need a terminal, run it directly, not from CI.

## Why privileged

The builder needs two capabilities that a normal container does not have:

1. Mount the freshly created `.ext3` file as a loop device
2. Register ARM binfmt handlers so armhf binaries of the second stage can run

ARM handlers are registered at container start, not at image build time, because the registration only succeeds in a privileged container.

## Output

Images land in the repository directory, which is mounted at `/work` inside the container. A custom `--out` must point inside the repository.

## Troubleshooting

`operation not permitted` means the daemon cannot start privileged containers. Docker Desktop must be installed natively for the platform.

`No files on the host` usually means `--out` pointed outside the mounted repository.

Root-owned files are fixed automatically: `build_docker.sh` chowns every `*.ext3` in the repository to the calling user.
