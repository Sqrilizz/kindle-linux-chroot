#!/bin/sh

CHROOT_IMAGE_DIR=${CHROOT_IMAGE_DIR:-/mnt/us}
CHROOT_MOUNT_ROOT=${CHROOT_MOUNT_ROOT:-/tmp}
CHROOT_KTERM_CANDIDATES=${CHROOT_KTERM_CANDIDATES:-"/mnt/us/extensions/kterm /mnt/us/kterm"}
CHROOT_DPI_HIGH=290
CHROOT_DPI_MID=200
CHROOT_MOUNT_OPTIONS=${CHROOT_MOUNT_OPTIONS:-noatime,nodiratime,commit=60}
CHROOT_TMPFS_SIZE=${CHROOT_TMPFS_SIZE:-64M}
CHROOT_VARTMPFS_SIZE=${CHROOT_VARTMPFS_SIZE:-32M}
CHROOT_RUN_TMPFS_SIZE=${CHROOT_RUN_TMPFS_SIZE:-16M}
CHROOT_SHM_TMPFS_SIZE=${CHROOT_SHM_TMPFS_SIZE:-32M}
CHROOT_LOG=${CHROOT_LOG:-/mnt/us/linuxchroot/last-run.log}
CHROOT_KTERM_LOG=${CHROOT_KTERM_LOG:-/mnt/us/linuxchroot/kterm.log}
CHROOT_LOCK=${CHROOT_LOCK:-/tmp/linuxchroot.lock}

chroot_log() {
    printf '%s %s\n' "$(date '+%Y-%m-%d %H:%M:%S')" "$*" >> "$CHROOT_LOG" 2>/dev/null
}

chroot_running() {
    [ -e "$CHROOT_LOCK" ] || return 1
    if [ -d "$CHROOT_LOCK" ]; then
        chroot_running_pid=$(cat "$CHROOT_LOCK/pid" 2>/dev/null)
    else
        chroot_running_pid=$(cat "$CHROOT_LOCK" 2>/dev/null)
    fi
    [ -n "$chroot_running_pid" ] || return 1
    kill -0 "$chroot_running_pid" 2>/dev/null
}

chroot_acquire_lock() {
    chroot_lock_tmp="$CHROOT_LOCK.tmp.$$"
    printf '%s\n' "$$" > "$chroot_lock_tmp" 2>/dev/null || return 1
    chroot_attempts=0
    while [ "$chroot_attempts" -lt 3 ]; do
        if ln "$chroot_lock_tmp" "$CHROOT_LOCK" 2>/dev/null; then
            rm -f "$chroot_lock_tmp" 2>/dev/null
            return 0
        fi
        if chroot_running; then
            rm -f "$chroot_lock_tmp" 2>/dev/null
            return 1
        fi
        if [ -e "$CHROOT_LOCK" ]; then
            chroot_stale="$CHROOT_LOCK.stale.$$"
            rm -rf "$chroot_stale" 2>/dev/null
            mv "$CHROOT_LOCK" "$chroot_stale" 2>/dev/null && rm -rf "$chroot_stale" 2>/dev/null
        fi
        chroot_attempts=$((chroot_attempts + 1))
    done
    rm -f "$chroot_lock_tmp" 2>/dev/null
    return 1
}

chroot_release_lock() {
    rm -rf "$CHROOT_LOCK" 2>/dev/null
}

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
    chroot_mount_target=$(printf '%s' "$1" | sed 's/ /\\040/g')
    awk -v m="$chroot_mount_target" '$2 == m {print; exit}' /proc/mounts 2>/dev/null | grep -q .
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

chroot_discover_display() {
    command -v pidof >/dev/null 2>&1 || return 0
    for chroot_pid in $(pidof cvm 2>/dev/null); do
        [ -r "/proc/$chroot_pid/environ" ] || continue
        for chroot_var in DISPLAY XAUTHORITY DBUS_SESSION_BUS_ADDRESS; do
            chroot_value=$(tr '\0' '\n' < "/proc/$chroot_pid/environ" 2>/dev/null | sed -n "s/^$chroot_var=//p" | head -n 1)
            if [ -n "$chroot_value" ]; then
                export "$chroot_var=$chroot_value"
            fi
        done
    done
}

chroot_usb_mount_options() {
    awk '$2 == "/mnt/us" {print $4; exit}' /proc/mounts 2>/dev/null
}

chroot_ensure_usb_exec() {
    chroot_options=$(chroot_usb_mount_options)
    case ,$chroot_options, in
        *,noexec,*)
            chroot_log "remounting /mnt/us without noexec"
            if command -v mntroot >/dev/null 2>&1; then
                mntroot rw 2>/dev/null
            fi
            mount -o remount,exec /mnt/us 2>/dev/null
            chroot_log "usb options after remount: $(chroot_usb_mount_options)"
            ;;
    esac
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
    chroot_umount_path "$chroot_mnt/run"
    chroot_umount_path "$chroot_mnt/dev/shm"
    chroot_umount_path "$chroot_mnt/sys"
    chroot_umount_path "$chroot_mnt/proc"
    chroot_umount_path "$chroot_mnt/dev/pts"
    chroot_umount_path "$chroot_mnt/dev"
    chroot_umount_path "$chroot_mnt/var/tmp"
    chroot_umount_path "$chroot_mnt/tmp"
    sync
    chroot_umount_path "$chroot_mnt"
    if chroot_is_mounted "$chroot_mnt"; then
        sleep 1
        chroot_umount_path "$chroot_mnt"
    fi
    if chroot_is_mounted "$chroot_mnt"; then
        chroot_log "still mounted: $chroot_mnt"
        printf 'Still mounted: %s\n' "$chroot_mnt"
        return 1
    fi
    rmdir "$chroot_mnt" 2>/dev/null
    chroot_log "unmounted: $chroot_mnt"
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

chroot_mount_tmpfs() {
    chroot_target=$1
    chroot_size=$2
    chroot_mode=$3
    if [ ! -d "$chroot_target" ]; then
        mkdir -p "$chroot_target" 2>/dev/null || return 0
    fi
    mount -t tmpfs -o "size=$chroot_size,mode=$chroot_mode" tmpfs "$chroot_target" 2>/dev/null || true
    return 0
}

chroot_mount() {
    chroot_image=$1
    chroot_mnt=$(chroot_mount_point "$chroot_image")
    if chroot_is_mounted "$chroot_mnt"; then
        return 0
    fi
    mkdir -p "$chroot_mnt" || return 1
    chroot_mount_flags=loop
    if [ -n "$CHROOT_MOUNT_OPTIONS" ]; then
        chroot_mount_flags="loop,$CHROOT_MOUNT_OPTIONS"
    fi
    if ! mount -o "$chroot_mount_flags" -t ext3 "$chroot_image" "$chroot_mnt"; then
        rmdir "$chroot_mnt" 2>/dev/null
        return 1
    fi
    mkdir -p "$chroot_mnt/dev" "$chroot_mnt/dev/pts" "$chroot_mnt/proc" \
        "$chroot_mnt/sys" "$chroot_mnt/run" "$chroot_mnt/tmp" "$chroot_mnt/var/tmp" 2>/dev/null
    chroot_mount_tmpfs "$chroot_mnt/tmp" "$CHROOT_TMPFS_SIZE" 1777
    chroot_mount_tmpfs "$chroot_mnt/var/tmp" "$CHROOT_VARTMPFS_SIZE" 1777
    chroot_mount_tmpfs "$chroot_mnt/run" "$CHROOT_RUN_TMPFS_SIZE" 755
    chroot_bind /dev "$chroot_mnt/dev" "$chroot_mnt" || return 1
    chroot_bind /dev/pts "$chroot_mnt/dev/pts" "$chroot_mnt" || return 1
    chroot_mount_tmpfs "$chroot_mnt/dev/shm" "$CHROOT_SHM_TMPFS_SIZE" 1777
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
            chroot_log "running $chroot_shell"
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
                chroot_log "running $chroot_shell through $chroot_loader_path"
                chroot "$chroot_mnt" "$chroot_loader_path" "$chroot_shell" -l
                return $?
            fi
        done
    fi
    chroot_busybox=$(chroot_host_busybox) || {
        chroot_log "no usable shell found in $chroot_mnt"
        printf 'No usable shell found in %s\n' "$chroot_mnt"
        return 1
    }
    chroot_log "running busybox shell from $chroot_busybox"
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
    if ! chroot_acquire_lock; then
        chroot_log "already running with pid ${chroot_running_pid:-unknown}"
        printf 'Linux Chroot is already running\n'
        return 0
    fi
    chroot_log "selected image: $chroot_image"
    printf 'Mounting %s\n' "$chroot_image"
    if ! chroot_mount "$chroot_image"; then
        chroot_log "mount failed: $chroot_image"
        printf 'Failed to mount %s\n' "$chroot_image"
        chroot_release_lock
        return 1
    fi
    chroot_mnt=$(chroot_mount_point "$chroot_image")
    chroot_log "mounted $chroot_image at $chroot_mnt"
    chroot_run_shell "$chroot_mnt"
    chroot_log "shell finished: $?"
    chroot_unmount "$chroot_mnt"
    chroot_release_lock
}

chroot_launch_start() {
    chroot_script=$1
    case $chroot_script in
        /*) ;;
        *) chroot_script="$(pwd)/$chroot_script" ;;
    esac
    chroot_log "launch requested: $chroot_script"
    if chroot_running; then
        chroot_log "already running with pid $chroot_running_pid"
        printf 'Linux Chroot is already running\n'
        return 0
    fi
    chroot_count=$(chroot_image_count)
    if [ "$chroot_count" -eq 0 ]; then
        chroot_log "no image found in $CHROOT_IMAGE_DIR"
        printf 'No .ext3 image found in %s\n' "$CHROOT_IMAGE_DIR"
        return 1
    fi
    chroot_kterm=$(chroot_find_kterm)
    if [ -z "$chroot_kterm" ]; then
        chroot_log "kterm not found in: $CHROOT_KTERM_CANDIDATES"
        printf 'kterm not found in: %s\n' "$CHROOT_KTERM_CANDIDATES"
        return 1
    fi
    chroot_layout=$(chroot_keyboard_layout "$chroot_kterm")
    chroot_command="sh $chroot_script __run"
    chroot_log "starting kterm: $chroot_command"
    chroot_discover_display
    chroot_ensure_usb_exec
    export DISPLAY=${DISPLAY:-:0.0}
    export TERM=xterm
    export TERMINFO="$chroot_kterm/vte/terminfo"
    chroot_log "display: $DISPLAY"
    chroot_log "usb options: $(chroot_usb_mount_options)"
    chroot_kterm_output=$CHROOT_KTERM_LOG
    : > "$chroot_kterm_output" 2>/dev/null
    set -- -e "$chroot_command"
    if [ -n "$chroot_layout" ]; then
        set -- -l "$chroot_layout" "$@"
    fi
    "$chroot_kterm/bin/kterm" "$@" >>"$chroot_kterm_output" 2>&1
    chroot_kterm_status=$?
    if [ "$chroot_kterm_status" -eq 126 ]; then
        chroot_log "kterm is not executable from /mnt/us, retrying from /tmp"
        if cp "$chroot_kterm/bin/kterm" /tmp/linuxchroot-kterm 2>/dev/null; then
            chmod 755 /tmp/linuxchroot-kterm
            /tmp/linuxchroot-kterm "$@" >>"$chroot_kterm_output" 2>&1
            chroot_kterm_status=$?
        fi
        rm -f /tmp/linuxchroot-kterm 2>/dev/null
    fi
    chroot_log "kterm finished: $chroot_kterm_status"
    if chroot_running; then
        chroot_log "another session is running, skipping cleanup"
    else
        chroot_release_lock
        chroot_stop_all >>"$CHROOT_LOG" 2>&1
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
