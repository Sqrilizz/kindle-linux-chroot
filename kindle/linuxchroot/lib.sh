#!/bin/sh

CHROOT_IMAGE_DIR=${CHROOT_IMAGE_DIR:-/mnt/us}
CHROOT_MOUNT_ROOT=${CHROOT_MOUNT_ROOT:-/tmp}
CHROOT_KTERM_CANDIDATES=${CHROOT_KTERM_CANDIDATES:-"/mnt/us/extensions/kterm /mnt/us/kterm"}
CHROOT_DPI_HIGH=290
CHROOT_DPI_MID=200

chroot_image_paths() {
    for chroot_image in "$CHROOT_IMAGE_DIR"/*.ext3; do
        [ -f "$chroot_image" ] || continue
        printf '%s\n' "$chroot_image"
    done
}

chroot_image_count() {
    chroot_image_paths | wc -l | tr -d ' '
}

chroot_image_at() {
    chroot_position=0
    chroot_wanted=$1
    chroot_image_paths | while IFS= read -r chroot_image; do
        chroot_position=$((chroot_position + 1))
        if [ "$chroot_position" -eq "$chroot_wanted" ]; then
            printf '%s\n' "$chroot_image"
            break
        fi
    done
}

chroot_image_name() {
    basename "$1" .ext3
}

chroot_mount_point() {
    printf '%s/%s\n' "$CHROOT_MOUNT_ROOT" "$(chroot_image_name "$1")"
}

chroot_is_mounted() {
    mount | grep -F " $1 " >/dev/null 2>&1
}

chroot_find_kterm() {
    printf '%s\n' "$CHROOT_KTERM_CANDIDATES" | tr ' ' '\n' | while IFS= read -r chroot_dir; do
        [ -n "$chroot_dir" ] || continue
        if [ -x "$chroot_dir/bin/kterm" ]; then
            printf '%s\n' "$chroot_dir"
            break
        fi
    done
}

chroot_dpi() {
    sed -n 's/.*(\([0-9][0-9]*\), [0-9][0-9]*).*/\1/p' /var/log/Xorg.0.log 2>/dev/null | head -n 1
}

chroot_keyboard_layout() {
    chroot_kterm=$1
    chroot_dpi_value=$(chroot_dpi)
    if [ "$chroot_dpi_value" -ge "$CHROOT_DPI_HIGH" ] 2>/dev/null; then
        printf '%s/layouts/keyboard-300dpi.xml\n' "$chroot_kterm"
    elif [ "$chroot_dpi_value" -ge "$CHROOT_DPI_MID" ] 2>/dev/null; then
        printf '%s/layouts/keyboard-200dpi.xml\n' "$chroot_kterm"
    fi
}

chroot_umount_path() {
    umount "$1" 2>/dev/null || umount -l "$1" 2>/dev/null || true
}

chroot_kill_users() {
    chroot_mnt=$1
    if command -v fuser >/dev/null 2>&1 && fuser -k -m "$chroot_mnt" >/dev/null 2>&1; then
        return 0
    fi
    for chroot_proc_root in /proc/[0-9]*/root; do
        chroot_proc_target=$(readlink "$chroot_proc_root" 2>/dev/null) || continue
        case $chroot_proc_target in
            "$chroot_mnt"|"$chroot_mnt"/*)
                chroot_pid=$(basename "$(dirname "$chroot_proc_root")")
                kill -9 "$chroot_pid" 2>/dev/null
                ;;
        esac
    done
}

chroot_unmount() {
    chroot_mnt=$1
    if ! chroot_is_mounted "$chroot_mnt"; then
        return 0
    fi
    chroot_kill_users "$chroot_mnt"
    chroot_umount_path "$chroot_mnt/run/dbus"
    chroot_umount_path "$chroot_mnt/sys"
    chroot_umount_path "$chroot_mnt/proc"
    chroot_umount_path "$chroot_mnt/dev/pts"
    chroot_umount_path "$chroot_mnt/dev"
    sync
    chroot_umount_path "$chroot_mnt"
    if chroot_is_mounted "$chroot_mnt"; then
        sleep 1
        chroot_umount_path "$chroot_mnt"
    fi
    if chroot_is_mounted "$chroot_mnt"; then
        printf 'Still mounted: %s\n' "$chroot_mnt"
        return 1
    fi
    rmdir "$chroot_mnt" 2>/dev/null
    printf 'Unmounted %s\n' "$chroot_mnt"
}

chroot_bind() {
    chroot_source=$1
    chroot_target=$2
    chroot_mnt_root=$3
    if ! mount -o bind "$chroot_source" "$chroot_target"; then
        chroot_unmount "$chroot_mnt_root" >/dev/null
        return 1
    fi
}

chroot_mount() {
    chroot_image=$1
    chroot_mnt=$(chroot_mount_point "$chroot_image")
    if chroot_is_mounted "$chroot_mnt"; then
        return 0
    fi
    mkdir -p "$chroot_mnt" || return 1
    if ! mount -o loop,noatime -t ext3 "$chroot_image" "$chroot_mnt"; then
        rmdir "$chroot_mnt" 2>/dev/null
        return 1
    fi
    mkdir -p "$chroot_mnt/dev" "$chroot_mnt/dev/pts" "$chroot_mnt/proc" \
        "$chroot_mnt/sys" "$chroot_mnt/run" 2>/dev/null
    chroot_bind /dev "$chroot_mnt/dev" "$chroot_mnt" || return 1
    chroot_bind /dev/pts "$chroot_mnt/dev/pts" "$chroot_mnt" || return 1
    chroot_bind /proc "$chroot_mnt/proc" "$chroot_mnt" || return 1
    chroot_bind /sys "$chroot_mnt/sys" "$chroot_mnt" || return 1
    if [ -d /run/dbus ] && [ -d "$chroot_mnt/run" ]; then
        mkdir -p "$chroot_mnt/run/dbus"
        mount -o bind /run/dbus "$chroot_mnt/run/dbus" 2>/dev/null || rmdir "$chroot_mnt/run/dbus" 2>/dev/null
    fi
    if [ -f /etc/resolv.conf ] && [ -d "$chroot_mnt/etc" ]; then
        rm -f "$chroot_mnt/etc/resolv.conf"
        cp /etc/resolv.conf "$chroot_mnt/etc/resolv.conf" 2>/dev/null
    fi
    if [ -f /etc/hosts ] && [ -d "$chroot_mnt/etc" ]; then
        cp /etc/hosts "$chroot_mnt/etc/hosts" 2>/dev/null
    fi
}

chroot_shell_works() {
    chroot "$1" "$2" -c true >/dev/null 2>&1
}

chroot_find_loader() {
    chroot_mnt=$1
    find "$chroot_mnt/usr/lib" "$chroot_mnt/lib" -maxdepth 2 -type f \
        \( -name 'ld-linux*.so.3' -o -name 'ld-musl-*.so.1' \) 2>/dev/null | head -n 1
}

chroot_host_busybox() {
    for chroot_busybox in /bin/busybox /usr/bin/busybox /sbin/busybox; do
        if [ -x "$chroot_busybox" ]; then
            printf '%s\n' "$chroot_busybox"
            return 0
        fi
    done
    return 1
}

chroot_run_shell() {
    chroot_mnt=$1
    for chroot_shell in /bin/bash /usr/bin/bash /bin/ash /bin/sh; do
        [ -x "$chroot_mnt$chroot_shell" ] || continue
        if chroot_shell_works "$chroot_mnt" "$chroot_shell"; then
            chroot "$chroot_mnt" "$chroot_shell" -l
            return $?
        fi
    done
    chroot_loader=$(chroot_find_loader "$chroot_mnt")
    if [ -n "$chroot_loader" ]; then
        chroot_loader_path=${chroot_loader#"$chroot_mnt"}
        for chroot_shell in /bin/bash /usr/bin/bash /bin/ash /bin/sh; do
            [ -x "$chroot_mnt$chroot_shell" ] || continue
            if chroot "$chroot_mnt" "$chroot_loader_path" "$chroot_shell" -c true >/dev/null 2>&1; then
                chroot "$chroot_mnt" "$chroot_loader_path" "$chroot_shell" -l
                return $?
            fi
        done
    fi
    chroot_busybox=$(chroot_host_busybox) || {
        printf 'No usable shell found in %s\n' "$chroot_mnt"
        return 1
    }
    cp "$chroot_busybox" "$chroot_mnt/.linuxchroot-busybox" || return 1
    chmod 755 "$chroot_mnt/.linuxchroot-busybox" || return 1
    chroot "$chroot_mnt" /.linuxchroot-busybox sh -l
    chroot_status=$?
    rm -f "$chroot_mnt/.linuxchroot-busybox" 2>/dev/null
    return $chroot_status
}

chroot_pick_image() {
    chroot_index=1
    chroot_count=$(chroot_image_count)
    if [ "$chroot_count" -eq 0 ]; then
        printf 'No .ext3 image found in %s\n' "$CHROOT_IMAGE_DIR" >&2
        return 1
    fi
    if [ "$chroot_count" -eq 1 ]; then
        chroot_image_at 1
        return 0
    fi
    while [ "$chroot_index" -le "$chroot_count" ]; do
        printf '%d) %s\n' "$chroot_index" "$(chroot_image_name "$(chroot_image_at "$chroot_index")")" >&2
        chroot_index=$((chroot_index + 1))
    done
    printf 'Choice [1]: ' >&2
    read -r chroot_choice
    case $chroot_choice in
        ''|*[!0-9]*) chroot_choice=1 ;;
    esac
    if [ "$chroot_choice" -lt 1 ] || [ "$chroot_choice" -gt "$chroot_count" ]; then
        chroot_choice=1
    fi
    chroot_image_at "$chroot_choice"
}

chroot_run() {
    chroot_image=${1:-}
    if [ -z "$chroot_image" ]; then
        chroot_image=$(chroot_pick_image) || return 1
    fi
    printf 'Mounting %s\n' "$chroot_image"
    if ! chroot_mount "$chroot_image"; then
        printf 'Failed to mount %s\n' "$chroot_image"
        return 1
    fi
    chroot_mnt=$(chroot_mount_point "$chroot_image")
    chroot_run_shell "$chroot_mnt"
    chroot_unmount "$chroot_mnt"
}

chroot_launch_start() {
    chroot_script=$1
    chroot_count=$(chroot_image_count)
    if [ "$chroot_count" -eq 0 ]; then
        printf 'No .ext3 image found in %s\n' "$CHROOT_IMAGE_DIR"
        return 1
    fi
    chroot_kterm=$(chroot_find_kterm)
    if [ -z "$chroot_kterm" ]; then
        printf 'kterm not found in: %s\n' "$CHROOT_KTERM_CANDIDATES"
        return 1
    fi
    if [ "$chroot_count" -eq 1 ]; then
        chroot_selected=$(chroot_image_at 1)
    else
        chroot_selected=""
    fi
    chroot_layout=$(chroot_keyboard_layout "$chroot_kterm")
    chroot_command="sh '$chroot_script' __run '$chroot_selected'"
    export TERM=xterm
    export TERMINFO="$chroot_kterm/vte/terminfo"
    if [ -n "$chroot_layout" ]; then
        "$chroot_kterm/bin/kterm" -l "$chroot_layout" -e "$chroot_command"
    else
        "$chroot_kterm/bin/kterm" -e "$chroot_command"
    fi
    if [ -n "$chroot_selected" ]; then
        chroot_unmount "$(chroot_mount_point "$chroot_selected")" >/dev/null 2>&1
    fi
}

chroot_stop_all() {
    chroot_mounts=$(awk -v root="$CHROOT_MOUNT_ROOT/" \
        '$1 ~ /^\/dev\/loop/ && index($2, root) == 1 {print $2}' /proc/mounts 2>/dev/null)
    if [ -z "$chroot_mounts" ]; then
        printf 'No chroot mounted.\n'
        return 0
    fi
    printf '%s\n' "$chroot_mounts" | while IFS= read -r chroot_mnt; do
        chroot_unmount "$chroot_mnt"
    done
}
