#!/bin/bash
set -euo pipefail

binfmt_registered() {
    [ -e /proc/sys/fs/binfmt_misc/qemu-arm ]
}

if ! binfmt_registered; then
    printf 'Registering armhf binfmt handlers\n'
    apt-get update -qq
    apt-get install -y -qq qemu-user-static >/dev/null
fi

exec bash scripts/build_rootfs.sh "$@"
