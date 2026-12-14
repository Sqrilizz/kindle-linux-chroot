#!/bin/bash
set -euo pipefail

DISTRO=""
SIZE_MB=""
OUTPUT_DIR="."
ROOTFS_URL=""
ROOTFS_FILE=""
DEBIAN_RELEASE="trixie"
DEBIAN_MIRROR="https://deb.debian.org/debian"
DEBIAN_SECURITY_MIRROR="https://security.debian.org/debian-security"
ALPINE_RELEASE="v3.22"
ALPINE_MIRROR="https://dl-cdn.alpinelinux.org/alpine"
ARCH_URL="https://mirrors.tuna.tsinghua.edu.cn/archlinuxarm/os/ArchLinuxARM-armv7-latest.tar.gz"
VOID_MIRROR="https://repo-default.voidlinux.org/live/current/"
DNS_SERVER=""
CHECKSUM=""
PASSWORD="kindle"
ASSUME_YES=0

MIN_IMAGE_MB=16
MAX_IMAGE_MB=4095
DEFAULT_SIZE_DEBIAN=1024
DEFAULT_SIZE_ALPINE=256
DEFAULT_SIZE_ARCH=2048
DEFAULT_SIZE_VOID=1024
DEFAULT_SIZE_CUSTOM=1024
FALLBACK_DNS="1.1.1.1"
KILOBYTES_PER_MEGABYTE=1024
CHECKSUM_LENGTH=64

usage() {
    cat <<'USAGE'
Usage: sudo build_rootfs.sh [options]

Options:
  --distro <name>           debian, alpine, arch, void or custom (default: debian)
  --size <MB>               Image size in megabytes (default depends on distro)
  --out <path>              Output directory (default: current directory)
  --rootfs-url <url>        Rootfs tarball URL for --distro custom
  --rootfs-file <path>      Local rootfs tarball for --distro custom
  --sha256 <hash>           Expected SHA-256 of the downloaded rootfs tarball
  --debian-release <name>   Debian release to bootstrap (default: trixie)
  --alpine-release <ver>    Alpine branch, for example v3.22 (default: v3.22)
  --dns <address>           Nameserver written into the rootfs
  --password <value>        Root password inside the rootfs (default: kindle)
  --yes                     Do not ask for confirmation
  -h, --help                Show this help
USAGE
}

die() {
    printf 'error: %s\n' "$*" >&2
    exit 1
}

usage_error() {
    printf 'error: %s\n\n' "$*" >&2
    usage >&2
    exit 1
}

require_root() {
    [ "$EUID" -eq 0 ] || die "this script must run as root, use sudo"
}

require_command() {
    command -v "$1" >/dev/null 2>&1 || die "missing host dependency: $1"
}

default_size() {
    case $1 in
        debian) printf '%s\n' "$DEFAULT_SIZE_DEBIAN" ;;
        alpine) printf '%s\n' "$DEFAULT_SIZE_ALPINE" ;;
        arch) printf '%s\n' "$DEFAULT_SIZE_ARCH" ;;
        void) printf '%s\n' "$DEFAULT_SIZE_VOID" ;;
        custom) printf '%s\n' "$DEFAULT_SIZE_CUSTOM" ;;
    esac
}

read_tty() {
    local prompt=$1
    local default=$2
    local value=""
    printf '%s [%s]: ' "$prompt" "$default" >/dev/tty
    read -r value < /dev/tty || true
    printf '%s' "${value:-$default}"
}

confirm_tty() {
    local prompt=$1
    local answer=""
    printf '%s [y/N]: ' "$prompt" >/dev/tty
    read -r answer < /dev/tty || true
    case $answer in
        y|Y|yes|YES) return 0 ;;
        *) return 1 ;;
    esac
}

interactive_menu() {
    if ! ( : < /dev/tty ) 2>/dev/null; then
        die "no terminal for interactive mode, pass --distro"
    fi
    printf 'Select distro:\n'
    printf '  1) debian\n'
    printf '  2) alpine\n'
    printf '  3) arch\n'
    printf '  4) void\n'
    printf '  5) custom\n'
    local choice
    choice=$(read_tty "Choice" "1")
    case $choice in
        1) DISTRO=debian ;;
        2) DISTRO=alpine ;;
        3) DISTRO=arch ;;
        4) DISTRO=void ;;
        5) DISTRO=custom ;;
        *) die "invalid choice: $choice" ;;
    esac
    SIZE_MB=$(read_tty "Image size in MB" "$(default_size "$DISTRO")")
    OUTPUT_DIR=$(read_tty "Output directory" ".")
    if [ "$DISTRO" = custom ]; then
        printf '  1) download from URL\n'
        printf '  2) use a local file\n'
        choice=$(read_tty "Choice" "1")
        if [ "$choice" = "2" ]; then
            ROOTFS_FILE=$(read_tty "Path to tarball" "")
        else
            ROOTFS_URL=$(read_tty "Rootfs URL" "")
        fi
    fi
    printf 'Distro: %s\n' "$DISTRO"
    printf 'Size: %s MB\n' "$SIZE_MB"
    printf 'Output: %s\n' "$OUTPUT_DIR"
    confirm_tty "Proceed" || die "aborted"
}

parse_args() {
    while [ $# -gt 0 ]; do
        case $1 in
            --distro) [ $# -ge 2 ] || usage_error "missing value for --distro"; DISTRO=$2; shift 2 ;;
            --size) [ $# -ge 2 ] || usage_error "missing value for --size"; SIZE_MB=$2; shift 2 ;;
            --out) [ $# -ge 2 ] || usage_error "missing value for --out"; OUTPUT_DIR=$2; shift 2 ;;
            --rootfs-url) [ $# -ge 2 ] || usage_error "missing value for --rootfs-url"; ROOTFS_URL=$2; shift 2 ;;
            --rootfs-file) [ $# -ge 2 ] || usage_error "missing value for --rootfs-file"; ROOTFS_FILE=$2; shift 2 ;;
            --sha256) [ $# -ge 2 ] || usage_error "missing value for --sha256"; CHECKSUM=$2; shift 2 ;;
            --debian-release) [ $# -ge 2 ] || usage_error "missing value for --debian-release"; DEBIAN_RELEASE=$2; shift 2 ;;
            --alpine-release) [ $# -ge 2 ] || usage_error "missing value for --alpine-release"; ALPINE_RELEASE=$2; shift 2 ;;
            --dns) [ $# -ge 2 ] || usage_error "missing value for --dns"; DNS_SERVER=$2; shift 2 ;;
            --password) [ $# -ge 2 ] || usage_error "missing value for --password"; PASSWORD=$2; shift 2 ;;
            --yes) ASSUME_YES=1; shift ;;
            -h|--help) usage; exit 0 ;;
            *) usage_error "unknown option: $1" ;;
        esac
    done
}

validate_arguments() {
    case $DISTRO in
        debian|alpine|arch|void|custom) ;;
        *) die "unsupported distro: $DISTRO" ;;
    esac
    [ -n "$SIZE_MB" ] || SIZE_MB=$(default_size "$DISTRO")
    case $SIZE_MB in
        ''|*[!0-9]*) die "size must be a number of megabytes" ;;
    esac
    if [ "$SIZE_MB" -lt "$MIN_IMAGE_MB" ] || [ "$SIZE_MB" -gt "$MAX_IMAGE_MB" ]; then
        die "size must be between $MIN_IMAGE_MB and $MAX_IMAGE_MB MB"
    fi
    case $PASSWORD in
        '') die "password must not be empty" ;;
        *:*) die "password must not contain ':'" ;;
    esac
    if printf '%s' "$PASSWORD" | grep -q '[[:cntrl:]]'; then
        die "password must not contain control characters"
    fi
    if [ -n "$DNS_SERVER" ]; then
        case $DNS_SERVER in
            *[!0-9A-Za-z.:-]*) die "dns must be an IP address or hostname" ;;
        esac
    fi
    if [ -n "$CHECKSUM" ]; then
        case $CHECKSUM in
            *[!0-9a-fA-F]*) die "sha256 must be a hexadecimal digest" ;;
        esac
        [ "${#CHECKSUM}" -eq "$CHECKSUM_LENGTH" ] || die "sha256 must contain $CHECKSUM_LENGTH characters"
    fi
    if [ "$DISTRO" = custom ]; then
        if [ -n "$ROOTFS_FILE" ] && [ -n "$ROOTFS_URL" ]; then
            die "use either --rootfs-file or --rootfs-url, not both"
        fi
        if [ -z "$ROOTFS_FILE" ] && [ -z "$ROOTFS_URL" ]; then
            die "--distro custom requires --rootfs-url or --rootfs-file"
        fi
        if [ -n "$ROOTFS_FILE" ] && [ ! -f "$ROOTFS_FILE" ]; then
            die "rootfs file not found: $ROOTFS_FILE"
        fi
    fi
    if [ -n "$CHECKSUM" ] && { [ "$DISTRO" = debian ] || [ "$DISTRO" = alpine ]; }; then
        die "--sha256 is only supported for arch, void and custom downloads"
    fi
}

check_binfmt() {
    if [ ! -e /proc/sys/fs/binfmt_misc/qemu-arm ]; then
        printf 'warning: armhf binfmt handlers are not registered\n' >&2
        printf 'warning: install qemu-user-static and binfmt-support, the chroot steps will fail otherwise\n' >&2
    fi
}

check_dependencies() {
    require_command truncate
    require_command mkfs.ext3
    require_command mount
    require_command umount
    if [ -n "$CHECKSUM" ]; then
        require_command sha256sum
    fi
    case $DISTRO in
        debian)
            require_command debootstrap
            require_command chroot
            require_command qemu-arm-static
            check_binfmt
            ;;
        alpine)
            require_command chroot
            require_command tar
            command -v curl >/dev/null 2>&1 || require_command wget
            check_binfmt
            ;;
        arch|void)
            require_command chroot
            require_command tar
            require_command qemu-arm-static
            command -v curl >/dev/null 2>&1 || require_command wget
            if [ "$DISTRO" = void ]; then
                require_command xz
                require_command sha256sum
            else
                require_command md5sum
            fi
            check_binfmt
            ;;
        custom)
            require_command chroot
            require_command tar
            command -v curl >/dev/null 2>&1 || require_command wget
            ;;
    esac
}

prepare_output() {
    mkdir -p "$OUTPUT_DIR"
    [ -d "$OUTPUT_DIR" ] || die "cannot create output directory: $OUTPUT_DIR"
    [ -w "$OUTPUT_DIR" ] || die "output directory is not writable: $OUTPUT_DIR"
    local available_mb
    available_mb=$(df -Pk "$OUTPUT_DIR" | awk -v kb="$KILOBYTES_PER_MEGABYTE" 'NR==2 {print int($4 / kb)}')
    [ -n "$available_mb" ] || die "cannot determine free space in $OUTPUT_DIR"
    if [ "$available_mb" -lt "$SIZE_MB" ]; then
        die "not enough free space in $OUTPUT_DIR: ${available_mb} MB available, ${SIZE_MB} MB needed"
    fi
    IMAGE_NAME="${DISTRO}.ext3"
    IMAGE_PATH="${OUTPUT_DIR}/${IMAGE_NAME}"
    if [ -e "$IMAGE_PATH" ] && [ "$ASSUME_YES" -eq 0 ]; then
        confirm_tty "Overwrite $IMAGE_PATH" || die "aborted"
    fi
}

select_dns() {
    if [ -n "$DNS_SERVER" ]; then
        printf '%s\n' "$DNS_SERVER"
        return 0
    fi
    local detected
    detected=$(awk '/^nameserver/ && $2 !~ /^127\./ {print $2; exit}' /etc/resolv.conf 2>/dev/null || true)
    printf '%s\n' "${detected:-$FALLBACK_DNS}"
}

verify_checksum() {
    local file=$1
    local expected=$2
    local algorithm=$3
    case $algorithm in
        md5) printf '%s  %s\n' "$expected" "$file" | md5sum -c - >/dev/null 2>&1 ;;
        *) printf '%s  %s\n' "$expected" "$file" | sha256sum -c - >/dev/null 2>&1 ;;
    esac
}

fetch() {
    local url=$1
    local destination=$2
    local expected=$CHECKSUM
    local algorithm="sha256"
    if [ $# -ge 3 ]; then
        expected=$3
    fi
    if [ $# -ge 4 ]; then
        algorithm=$4
    fi
    printf 'Downloading %s\n' "$url" >&2
    if command -v curl >/dev/null 2>&1; then
        curl -fSL --retry 3 --retry-delay 2 -o "$destination" "$url" || return 1
    else
        wget -O "$destination" "$url" || return 1
    fi
    if [ -n "$expected" ]; then
        if ! verify_checksum "$destination" "$expected" "$algorithm"; then
            rm -f "$destination"
            die "checksum mismatch for $url"
        fi
    fi
}

write_resolv_conf() {
    local dns
    dns=$(select_dns)
    rm -f "$MNT_DIR/etc/resolv.conf"
    printf 'nameserver %s\n' "$dns" > "$MNT_DIR/etc/resolv.conf"
}

write_host_files() {
    local hostname=$1
    printf '%s\n' "$hostname" > "$MNT_DIR/etc/hostname"
    {
        printf '127.0.0.1 localhost\n'
        printf '127.0.1.1 %s\n' "$hostname"
    } > "$MNT_DIR/etc/hosts"
}

set_password() {
    printf 'root:%s\n' "$PASSWORD" | chroot "$MNT_DIR" "$@"
}

install_kindle_profile() {
    local color=$1
    local hostname=$2
    local package_command=$3
    local distro_name=$4
    local prompt
    prompt="\\[\\033[${color}m\\]root@${hostname}:\\w# \\[\\033[0m\\]"
    mkdir -p "$MNT_DIR/etc/profile.d"
    {
        printf 'export LANG=C.UTF-8\n'
        printf 'export LC_ALL=C.UTF-8\n'
        printf "export PS1='%s'\n" "$prompt"
        cat <<'PROFILE'

alias quit='exit'

echo "Connected to __DISTRO_NAME__. Type /help for commands."
PROFILE
    } > "$MNT_DIR/etc/profile.d/kindle.sh"

    cat > "$MNT_DIR/landscape" <<'HELPER'
#!/bin/sh
echo 1 > /sys/class/graphics/fb0/rotate 2>/dev/null || xrandr -o right 2>/dev/null || echo "Rotation failed"
HELPER
    cat > "$MNT_DIR/portrait" <<'HELPER'
#!/bin/sh
echo 0 > /sys/class/graphics/fb0/rotate 2>/dev/null || xrandr -o normal 2>/dev/null || echo "Rotation failed"
HELPER
    cat > "$MNT_DIR/rotate" <<'HELPER'
#!/bin/sh
current=$(cat /sys/class/graphics/fb0/rotate 2>/dev/null)
if [ "$current" = "0" ] || [ "$current" = "2" ]; then
    /landscape
else
    /portrait
fi
HELPER
    cat > "$MNT_DIR/help" <<'HELPER'
#!/bin/sh
echo "Commands:"
echo "  exit        leave the chroot and unmount the image"
echo "  /landscape  rotate the display to landscape"
echo "  /portrait   rotate the display to portrait"
echo "  /rotate     toggle rotation"
echo "  /info       memory, disk and kernel information"
echo "  /wifi       show the wireless address"
echo "  /ssh        start dropbear on port 2222"
HELPER
    cat > "$MNT_DIR/info" <<'HELPER'
#!/bin/sh
echo "Kindle __DISTRO_NAME__ chroot"
echo "Kernel: $(uname -r)"
echo "Memory: $(free -m | awk '/Mem:/ {printf "%dMB used of %dMB", $3, $2}')"
echo "Disk:   $(df -h / | awk 'NR==2 {printf "%s used of %s (%s)", $3, $2, $5}')"
HELPER
    cat > "$MNT_DIR/wifi" <<'HELPER'
#!/bin/sh
address=$(ip addr show wlan0 2>/dev/null | awk '/inet / {print $2}' | cut -d/ -f1)
if [ -n "$address" ]; then
    echo "Wireless address: $address"
else
    echo "No wireless connection"
fi
HELPER
    cat > "$MNT_DIR/ssh" <<'HELPER'
#!/bin/sh
if ! command -v dropbear >/dev/null 2>&1; then
    echo "Installing dropbear"
    __PKG_INSTALL__ || {
        echo "dropbear installation failed"
        exit 1
    }
    if ! command -v dropbear >/dev/null 2>&1; then
        echo "dropbear is not available after installation"
        exit 1
    fi
fi
mkdir -p /etc/dropbear
if command -v killall >/dev/null 2>&1; then
    killall dropbear 2>/dev/null
fi
dropbear -R -p 0.0.0.0:2222 -B || {
    echo "dropbear failed to start"
    exit 1
}
echo "SSH running on port 2222"
/wifi
HELPER
    chmod 755 "$MNT_DIR/landscape" "$MNT_DIR/portrait" "$MNT_DIR/rotate" \
        "$MNT_DIR/help" "$MNT_DIR/info" "$MNT_DIR/wifi" "$MNT_DIR/ssh"

    local escaped_package
    local escaped_name
    escaped_package=$(printf '%s' "$package_command" | sed 's/[\\&|]/\\&/g')
    escaped_name=$(printf '%s' "$distro_name" | sed 's/[\\&|]/\\&/g')
    sed -i "s|__PKG_INSTALL__|$escaped_package|" "$MNT_DIR/etc/profile.d/kindle.sh" "$MNT_DIR/ssh"
    sed -i "s|__DISTRO_NAME__|$escaped_name|" "$MNT_DIR/etc/profile.d/kindle.sh" "$MNT_DIR/info"
}

install_qemu() {
    mkdir -p "$MNT_DIR/usr/bin"
    cp "$(command -v qemu-arm-static)" "$MNT_DIR/usr/bin/"
}

remove_qemu() {
    rm -f "$MNT_DIR/usr/bin/qemu-arm-static"
}

list_url() {
    if command -v curl >/dev/null 2>&1; then
        curl -fsSL "$1"
    else
        wget -qO- "$1"
    fi
}

create_image() {
    printf 'Creating %s with %s MB\n' "$IMAGE_PATH" "$SIZE_MB"
    truncate -s "${SIZE_MB}M" "$IMAGE_PATH"
    mkfs.ext3 -F "$IMAGE_PATH" >/dev/null
    mount -o loop "$IMAGE_PATH" "$MNT_DIR"
}

build_debian() {
    printf 'Bootstrapping Debian %s for armhf\n' "$DEBIAN_RELEASE"
    debootstrap --arch=armhf --variant=minbase --include=passwd --foreign \
        "$DEBIAN_RELEASE" "$MNT_DIR" "$DEBIAN_MIRROR"
    install_qemu
    write_resolv_conf
    printf 'Running the Debian second stage\n'
    chroot "$MNT_DIR" /debootstrap/debootstrap --second-stage
    cat > "$MNT_DIR/etc/apt/sources.list" <<EOF
deb $DEBIAN_MIRROR $DEBIAN_RELEASE main
deb $DEBIAN_MIRROR $DEBIAN_RELEASE-updates main
deb $DEBIAN_SECURITY_MIRROR $DEBIAN_RELEASE-security main
EOF
    write_host_files kindle
    set_password /usr/sbin/chpasswd || die "failed to set the root password"
    chroot "$MNT_DIR" /bin/bash -c 'apt-get clean; rm -rf /var/lib/apt/lists/*'
    remove_qemu
    install_kindle_profile "1" "kindle" "apt-get update -qq && apt-get install -y -qq dropbear" "Debian"
}

apk_static_binary() {
    local host_arch=$1
    local base_url=$2
    local package
    package=$(list_url "$base_url/" | grep -o 'apk-tools-static-[0-9][^"]*\.apk' | sort -u | tail -n 1)
    [ -n "$package" ] || die "cannot find apk-tools-static in $base_url"
    fetch "$base_url/$package" "$APK_DIR/apk-tools-static.apk"
    tar -xzf "$APK_DIR/apk-tools-static.apk" -C "$APK_DIR"
    printf '%s\n' "$APK_DIR/sbin/apk.static"
}

build_alpine() {
    printf 'Bootstrapping Alpine %s for armhf\n' "$ALPINE_RELEASE"
    local host_arch
    case $(uname -m) in
        aarch64|arm64) host_arch=aarch64 ;;
        armv7l|armv6l|armhf|armv8l) host_arch=armhf ;;
        *) host_arch=x86_64 ;;
    esac
    local main_repository="$ALPINE_MIRROR/$ALPINE_RELEASE/main"
    local community_repository="$ALPINE_MIRROR/$ALPINE_RELEASE/community"
    local apk_static
    APK_DIR="$WORK_DIR/apk-tools-static"
    mkdir -p "$APK_DIR"
    apk_static=$(apk_static_binary "$host_arch" "$main_repository/$host_arch")
    chmod +x "$apk_static"
    "$apk_static" add --initdb --arch armhf --root "$MNT_DIR" --no-cache \
        --repository "$main_repository" --allow-untrusted --no-scripts alpine-keys
    "$apk_static" add --arch armhf --root "$MNT_DIR" --no-cache \
        --keys-dir "$MNT_DIR/etc/apk/keys" \
        --repository "$main_repository" \
        --repository "$community_repository" \
        --no-scripts alpine-base apk-tools-static
    if command -v qemu-arm-static >/dev/null 2>&1; then
        install_qemu
        chroot "$MNT_DIR" /bin/busybox --install -s 2>/dev/null || true
    fi
    if [ ! -e "$MNT_DIR/bin/sh" ]; then
        ln -sf busybox "$MNT_DIR/bin/sh"
    fi
    if [ ! -e "$MNT_DIR/usr/sbin/chpasswd" ]; then
        mkdir -p "$MNT_DIR/usr/sbin"
        ln -sf /bin/busybox "$MNT_DIR/usr/sbin/chpasswd"
    fi
    write_resolv_conf
    write_host_files alpine
    {
        printf '%s\n' "$main_repository"
        printf '%s\n' "$community_repository"
    } > "$MNT_DIR/etc/apk/repositories"
    set_password /usr/sbin/chpasswd || die "failed to set the root password"
    remove_qemu
    install_kindle_profile "1;32" "alpine" "apk update -q && apk add dropbear" "Alpine"
}

extract_rootfs() {
    local archive=$1
    if command -v bsdtar >/dev/null 2>&1; then
        bsdtar -xpf "$archive" -C "$MNT_DIR"
    else
        tar -xpf "$archive" -C "$MNT_DIR" --numeric-owner
    fi
}

arch_checksum() {
    local checksum
    checksum=$(list_url "${ARCH_URL}.md5" | awk '{print $1; exit}')
    case $checksum in
        ''|*[!0-9a-fA-F]*) die "cannot read the Arch Linux ARM checksum" ;;
    esac
    [ "${#checksum}" -eq 32 ] || die "unexpected Arch Linux ARM checksum length"
    printf '%s\n' "$checksum"
}

build_arch() {
    printf 'Bootstrapping Arch Linux ARM\n'
    local tarball="$WORK_DIR/ArchLinuxARM-armv7-latest.tar.gz"
    local checksum=$CHECKSUM
    local algorithm="sha256"
    if [ -z "$checksum" ]; then
        checksum=$(arch_checksum)
        algorithm="md5"
    fi
    fetch "$ARCH_URL" "$tarball" "$checksum" "$algorithm"
    extract_rootfs "$tarball"
    write_resolv_conf
    write_host_files kindle
    install_qemu
    set_password /bin/bash -c chpasswd || die "failed to set the root password"
    remove_qemu
    install_kindle_profile "1;34" "kindle" "pacman -Sy --noconfirm dropbear" "Arch"
}

void_package_name() {
    local package
    package=$(list_url "$VOID_MIRROR" | grep -o 'void-armv7l-ROOTFS-[0-9][^"]*\.tar\.xz' | sort -u | tail -n 1)
    [ -n "$package" ] || die "cannot find a Void armv7l rootfs in $VOID_MIRROR"
    printf '%s\n' "$package"
}

void_checksum() {
    local package=$1
    local checksum
    checksum=$(list_url "${VOID_MIRROR}sha256sum.txt" | awk -v package="$package" '
        $1 == "SHA256" && $2 == "(" package ")" && $3 == "=" {print $4; exit}
    ')
    case $checksum in
        ''|*[!0-9a-fA-F]*) die "cannot read the Void Linux checksum for $package" ;;
    esac
    [ "${#checksum}" -eq "$CHECKSUM_LENGTH" ] || die "unexpected Void Linux checksum length"
    printf '%s\n' "$checksum"
}

build_void() {
    printf 'Bootstrapping Void Linux\n'
    local package tarball checksum
    package=$(void_package_name)
    checksum=$CHECKSUM
    if [ -z "$checksum" ]; then
        checksum=$(void_checksum "$package")
    fi
    printf 'Downloading %s\n' "$package"
    tarball="$WORK_DIR/$package"
    fetch "$VOID_MIRROR/$package" "$tarball" "$checksum" sha256
    extract_rootfs "$tarball"
    [ -d "$MNT_DIR/etc" ] || die "rootfs extraction failed"
    write_resolv_conf
    write_host_files void
    install_qemu
    if ! set_password /bin/bash -c chpasswd 2>/dev/null; then
        set_password /bin/sh -c chpasswd || die "failed to set the root password"
    fi
    remove_qemu
    install_kindle_profile "1;33" "void" "xbps-install -S dropbear" "Void"
}

build_custom() {
    printf 'Building a custom rootfs image\n'
    local tarball
    if [ -n "$ROOTFS_FILE" ]; then
        tarball=$ROOTFS_FILE
        if [ -n "$CHECKSUM" ] && ! verify_checksum "$tarball" "$CHECKSUM" sha256; then
            die "checksum mismatch for $tarball"
        fi
    else
        local archive_name
        archive_name=$(basename "${ROOTFS_URL%%\?*}")
        [ -n "$archive_name" ] && [ "$archive_name" != "/" ] || die "cannot determine a file name from $ROOTFS_URL"
        tarball="$WORK_DIR/$archive_name"
        fetch "$ROOTFS_URL" "$tarball"
    fi
    extract_rootfs "$tarball"
    [ -d "$MNT_DIR/etc" ] || die "rootfs extraction failed"
    write_resolv_conf
    write_host_files kindle
    if command -v qemu-arm-static >/dev/null 2>&1; then
        install_qemu
        if [ -x "$MNT_DIR/bin/bash" ] || [ -x "$MNT_DIR/usr/bin/bash" ]; then
            set_password /bin/bash -c chpasswd || printf 'warning: could not set the root password\n' >&2
        fi
        remove_qemu
    else
        printf 'warning: qemu-arm-static is missing, the root password was not changed\n' >&2
    fi
    install_kindle_profile "1;35" "kindle" "echo \"install dropbear with the distro package manager\"" "Custom"
}

finalize_image() {
    local status=$?
    trap - EXIT
    if mount | grep -F " $MNT_DIR " >/dev/null 2>&1; then
        umount "$MNT_DIR" 2>/dev/null || umount -l "$MNT_DIR" 2>/dev/null || true
    fi
    rmdir "$MNT_DIR" 2>/dev/null || true
    if [ "$status" -ne 0 ] && [ -f "$IMAGE_PATH" ]; then
        rm -f "$IMAGE_PATH"
    fi
    rm -rf "$WORK_DIR"
    exit "$status"
}

report_success() {
    if [ -n "${SUDO_UID:-}" ] && [ -n "${SUDO_GID:-}" ]; then
        chown "$SUDO_UID:$SUDO_GID" "$IMAGE_PATH" 2>/dev/null || true
    fi
    printf 'Image ready: %s\n' "$IMAGE_PATH"
    printf 'Copy it to the Kindle as /mnt/us/%s, then open Linux Chroot in the library.\n' "$IMAGE_NAME"
}

main() {
    parse_args "$@"
    if [ -z "$DISTRO" ]; then
        interactive_menu
    fi
    validate_arguments
    require_root
    check_dependencies
    prepare_output
    WORK_DIR=$(mktemp -d /tmp/kindle-chroot-work.XXXXXX)
    MNT_DIR=$(mktemp -d /tmp/kindle-chroot-build.XXXXXX)
    trap finalize_image EXIT
    create_image
    case $DISTRO in
        debian) build_debian ;;
        alpine) build_alpine ;;
        arch) build_arch ;;
        void) build_void ;;
        custom) build_custom ;;
    esac
    umount "$MNT_DIR"
    rmdir "$MNT_DIR" 2>/dev/null || true
    report_success
}

main "$@"
