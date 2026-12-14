#!/bin/sh

APP_DIR=${CHROOT_APP_DIR:-/mnt/us/linuxchroot}
IMAGE_DIR=${CHROOT_IMAGE_DIR:-/mnt/us}

section() {
    printf '\n== %s ==\n' "$1"
}

section "System"
printf 'Kernel: %s\n' "$(uname -r)"
printf 'Uptime: %s seconds\n' "$(cut -d. -f1 /proc/uptime)"
printf 'CPU governor: %s\n' "$(cat /sys/devices/system/cpu/cpu0/cpufreq/scaling_governor 2>/dev/null || printf 'unknown')"
awk '/MemTotal|MemAvailable|SwapTotal|SwapFree/ {printf "%s %d MB\n", $1, $2 / 1024}' /proc/meminfo
if [ -e /sys/block/zram0 ]; then
    printf 'zram: available\n'
else
    printf 'zram: not available\n'
fi

section "Images"
chroot_image_found=0
for chroot_image in "$IMAGE_DIR"/*.ext3; do
    [ -f "$chroot_image" ] || continue
    chroot_image_found=1
    printf '%s (%s)\n' "$chroot_image" "$(du -h "$chroot_image" | cut -f1)"
done
if [ "$chroot_image_found" -eq 0 ]; then
    printf 'none\n'
fi

section "Space"
if [ -d "$IMAGE_DIR" ]; then
    df -h "$IMAGE_DIR" | awk 'NR == 2 {printf "used %s of %s, %s available\n", $3, $2, $4}'
else
    printf '%s does not exist\n' "$IMAGE_DIR"
fi

section "Mounts"
chroot_mount_lines=$(awk '$1 ~ /^\/dev\/loop/ {print $1, $2, $3}' /proc/mounts 2>/dev/null)
if [ -n "$chroot_mount_lines" ]; then
    printf '%s\n' "$chroot_mount_lines"
else
    printf 'no loop mounts\n'
fi

section "Device nodes"
if awk '$2 == "/dev/pts" {found = 1} END {exit !found}' /proc/mounts 2>/dev/null; then
    printf '/dev/pts mounted\n'
else
    printf '/dev/pts is not mounted\n'
fi
printf 'loop devices: %s\n' "$(ls /dev/loop* 2>/dev/null | wc -l | tr -d ' ')"

section "USB mount"
chroot_usb_options=$(awk '$2 == "/mnt/us" {print $4; exit}' /proc/mounts 2>/dev/null)
printf '/mnt/us options: %s\n' "${chroot_usb_options:-not mounted}"
case ,$chroot_usb_options, in
    *,noexec,*) printf 'noexec is set, the launcher remounts /mnt/us automatically\n' ;;
esac

section "kterm"
chroot_kterm=""
for chroot_candidate in /mnt/us/extensions/kterm /mnt/us/kterm; do
    if [ -x "$chroot_candidate/bin/kterm" ]; then
        chroot_kterm=$chroot_candidate
        break
    fi
done
if [ -n "$chroot_kterm" ]; then
    printf 'found at %s\n' "$chroot_kterm"
else
    printf 'not found in /mnt/us/extensions/kterm or /mnt/us/kterm\n'
fi

section "Display"
printf 'DISPLAY: %s\n' "${DISPLAY:-not set}"

section "sh_integration"
if command -v sqlite3 >/dev/null 2>&1; then
    chroot_registration=$(sqlite3 /var/local/appreg.db \
        "select value from properties where handlerId='com.notmarek.shell_integration.launcher' and name='command';" 2>/dev/null)
    if [ -n "$chroot_registration" ]; then
        printf 'launcher: %s\n' "$chroot_registration"
    else
        printf 'sh_integration launcher is not registered\n'
    fi
else
    printf 'sqlite3 is not available\n'
fi

section "Network"
chroot_address=$(ip addr show wlan0 2>/dev/null | awk '/inet / {print $2}' | cut -d/ -f1)
if [ -n "$chroot_address" ]; then
    printf 'Wi-Fi: %s\n' "$chroot_address"
else
    printf 'Wi-Fi: not connected\n'
fi
chroot_gateway=$(ip route 2>/dev/null | awk '/default/ {print $3; exit}')
printf 'Gateway: %s\n' "${chroot_gateway:-none}"

section "SSH"
if awk 'NR > 1 && $2 ~ /:08AE$/ {found = 1} END {exit !found}' /proc/net/tcp 2>/dev/null; then
    printf 'port 2222 is listening\n'
else
    printf 'port 2222 is not listening\n'
fi

section "Logs"
for chroot_log in last-run.log kterm.log; do
    if [ -f "$APP_DIR/$chroot_log" ]; then
        printf '\n-- %s --\n' "$chroot_log"
        tail -n 10 "$APP_DIR/$chroot_log"
    fi
done
