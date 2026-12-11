#!/bin/sh
set -eu

REPOSITORY_DIR=$(cd "$(dirname "$0")/.." && pwd)
TEST_DIR=$(mktemp -d)
trap 'rm -rf "$TEST_DIR"' EXIT

mkdir -p "$TEST_DIR/images" "$TEST_DIR/kterm/bin" "$TEST_DIR/mnt"
: > "$TEST_DIR/images/alpha.ext3"
: > "$TEST_DIR/images/beta.ext3"

cat > "$TEST_DIR/kterm/bin/kterm" <<'EOF'
#!/bin/sh
printf '%s\n' "$*" > "$KTERM_ARGS_FILE"
EOF
chmod +x "$TEST_DIR/kterm/bin/kterm"

export CHROOT_IMAGE_DIR="$TEST_DIR/images"
export CHROOT_MOUNT_ROOT="$TEST_DIR/mnt"
export CHROOT_KTERM_CANDIDATES="$TEST_DIR/kterm"
export KTERM_ARGS_FILE="$TEST_DIR/kterm-args"
. "$REPOSITORY_DIR/kindle/linuxchroot/lib.sh"

[ "$(chroot_image_count)" = "2" ]
[ "$(chroot_image_name "$TEST_DIR/images/alpha.ext3")" = "alpha" ]
[ "$(chroot_mount_point "$TEST_DIR/images/alpha.ext3")" = "$TEST_DIR/mnt/alpha" ]
[ "$(chroot_image_at 1)" = "$TEST_DIR/images/alpha.ext3" ]
[ "$(chroot_image_at 2)" = "$TEST_DIR/images/beta.ext3" ]
[ "$(chroot_find_kterm)" = "$TEST_DIR/kterm" ]

selection=$(printf '2\n' | chroot_pick_image 2>/dev/null)
[ "$selection" = "$TEST_DIR/images/beta.ext3" ]

default_selection=$(printf '\n' | chroot_pick_image 2>/dev/null)
[ "$default_selection" = "$TEST_DIR/images/alpha.ext3" ]

invalid_selection=$(printf '9\n' | chroot_pick_image 2>/dev/null)
[ "$invalid_selection" = "$TEST_DIR/images/alpha.ext3" ]

mkdir -p "$TEST_DIR/empty"
CHROOT_IMAGE_DIR="$TEST_DIR/empty"
if chroot_pick_image >/dev/null 2>&1; then
    exit 1
fi
CHROOT_IMAGE_DIR="$TEST_DIR/images"

chroot_launch_start /mnt/us/documents/LinuxChroot.sh
[ "$(cat "$KTERM_ARGS_FILE")" = "-e sh /mnt/us/documents/LinuxChroot.sh __run" ]

cd "$REPOSITORY_DIR"
chroot_launch_start LinuxChroot.sh
[ "$(cat "$KTERM_ARGS_FILE")" = "-e sh $REPOSITORY_DIR/LinuxChroot.sh __run" ]

printf 'lib tests passed\n'
