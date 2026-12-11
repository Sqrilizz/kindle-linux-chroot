#!/bin/bash
set -euo pipefail

BYTES_PER_MB=1048576
BYTES_PER_MB_MASK=$((BYTES_PER_MB - 1))
FSCK_CLEAN=0
FSCK_FIXED=1
ASSUME_YES=0
ARGS=()

usage() {
    cat <<'USAGE'
Usage: sudo resize_ext3.sh [options] <image.ext3> <new_size_mb>

Options:
  -y, --yes   Do not ask for confirmation
  -h, --help  Show this help

The image must not be mounted or attached to a loop device.
Growing is safe. Shrinking requires free space inside the filesystem
and refuses to run when data would be lost.
USAGE
}

die() {
    printf 'error: %s\n' "$*" >&2
    exit 1
}

require_root() {
    [ "$EUID" -eq 0 ] || die "this script must run as root, use sudo"
}

require_command() {
    command -v "$1" >/dev/null 2>&1 || die "missing dependency: $1"
}

parse_args() {
    while [ $# -gt 0 ]; do
        case $1 in
            -y|--yes) ASSUME_YES=1; shift ;;
            -h|--help) usage; exit 0 ;;
            -*) die "unknown option: $1" ;;
            *) ARGS+=("$1"); shift ;;
        esac
    done
    [ "${#ARGS[@]}" -eq 2 ] || {
        usage >&2
        exit 1
    }
}

image_size_mb() {
    local bytes
    bytes=$(stat -c%s "$1")
    printf '%s\n' "$((bytes / BYTES_PER_MB))"
}

filesystem_size_mb() {
    local blocks block_size
    blocks=$(tune2fs -l "$1" 2>/dev/null | awk '/Block count:/ {print $3}')
    block_size=$(tune2fs -l "$1" 2>/dev/null | awk '/Block size:/ {print $3}')
    [ -n "$blocks" ] && [ -n "$block_size" ] || die "cannot read filesystem geometry from $1"
    printf '%s\n' "$((blocks * block_size / BYTES_PER_MB))"
}

check_image_available() {
    local image=$1
    [ -f "$image" ] || die "file not found: $image"
    if losetup -j "$image" 2>/dev/null | grep -q .; then
        die "image is attached to a loop device, detach it first"
    fi
    if mount | grep -F "$image" >/dev/null 2>&1; then
        die "image is mounted, unmount it first"
    fi
}

check_filesystem() {
    local image=$1
    local status=0
    e2fsck -fp "$image" || status=$?
    case $status in
        "$FSCK_CLEAN"|"$FSCK_FIXED") return 0 ;;
        *) die "filesystem check failed with status $status, run e2fsck -y $image" ;;
    esac
}

confirm() {
    if [ "$ASSUME_YES" -eq 1 ]; then
        return 0
    fi
    local answer=""
    printf '%s [y/N]: ' "$1"
    read -r answer || true
    case $answer in
        y|Y|yes|YES) return 0 ;;
        *) return 1 ;;
    esac
}

grow_image() {
    local image=$1
    local new_mb=$2
    printf 'Growing file to %s MB\n' "$new_mb"
    truncate -s "${new_mb}M" "$image"
}

shrink_image() {
    local image=$1
    local new_mb=$2
    local block_size
    local blocks
    local filesystem_bytes
    printf 'Shrinking filesystem to %s MB\n' "$new_mb"
    resize2fs "$image" "${new_mb}M" || die "resize2fs refused to shrink to ${new_mb} MB"
    block_size=$(tune2fs -l "$image" 2>/dev/null | awk '/Block size:/ {print $3}')
    blocks=$(tune2fs -l "$image" 2>/dev/null | awk '/Block count:/ {print $3}')
    filesystem_bytes=$((blocks * block_size))
    truncate -s "$(((filesystem_bytes + BYTES_PER_MB_MASK) / BYTES_PER_MB))M" "$image"
}

main() {
    parse_args "$@"
    local image=${ARGS[0]}
    local new_mb=${ARGS[1]}
    case $new_mb in
        ''|*[!0-9]*) die "new size must be a number of megabytes" ;;
    esac
    [ "$new_mb" -gt 0 ] || die "new size must be greater than zero"
    require_root
    for command in truncate stat e2fsck resize2fs losetup tune2fs; do
        require_command "$command"
    done
    check_image_available "$image"
    local current_mb filesystem_mb
    current_mb=$(image_size_mb "$image")
    filesystem_mb=$(filesystem_size_mb "$image")
    printf 'Image: %s\n' "$image"
    printf 'File size: %s MB\n' "$current_mb"
    printf 'Filesystem size: %s MB\n' "$filesystem_mb"
    printf 'Target size: %s MB\n' "$new_mb"
    if [ "$new_mb" -eq "$current_mb" ]; then
        printf 'Nothing to do, target size equals the current file size\n'
        exit 0
    fi
    if [ "$new_mb" -lt "$current_mb" ] && [ "$new_mb" -gt "$filesystem_mb" ]; then
        printf 'The file is larger than the filesystem, use %s to trim the file\n' "$filesystem_mb"
        exit 1
    fi
    confirm "Proceed" || die "aborted"
    if [ "$new_mb" -gt "$current_mb" ]; then
        grow_image "$image" "$new_mb"
    fi
    check_filesystem "$image"
    if [ "$new_mb" -gt "$current_mb" ]; then
        printf 'Resizing filesystem\n'
        resize2fs "$image"
    else
        shrink_image "$image" "$new_mb"
    fi
    printf 'Verifying\n'
    check_filesystem "$image"
    printf 'Done, new file size is %s MB\n' "$(image_size_mb "$image")"
}

main "$@"
