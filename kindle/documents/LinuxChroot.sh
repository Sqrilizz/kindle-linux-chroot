#!/bin/sh
# Name: Linux Chroot
# Author: sqrilizz
# Icon: /mnt/us/linuxchroot/icon.png

. /mnt/us/linuxchroot/lib.sh

case ${1:-} in
    __run)
        shift
        chroot_run "${1:-}"
        ;;
    *)
        chroot_launch_start "$0"
        ;;
esac
