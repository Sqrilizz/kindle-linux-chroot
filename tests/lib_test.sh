#!/bin/sh
set -eu

REPOSITORY_DIR=$(cd "$(dirname "$0")/.." && pwd)
TEST_DIR=$(mktemp -d)
trap 'rm -rf "$TEST_DIR"' EXIT

mkdir -p "$TEST_DIR/images" "$TEST_DIR/kterm/bin"
: > "$TEST_DIR/images/alpha.ext3"
: > "$TEST_DIR/images/beta.ext3"
: > "$TEST_DIR/kterm/bin/kterm"
chmod +x "$TEST_DIR/kterm/bin/kterm"

export CHROOT_IMAGE_DIR="$TEST_DIR/images"
export CHROOT_KTERM_CANDIDATES="$TEST_DIR/kterm"
. "$REPOSITORY_DIR/kindle/linuxchroot/lib.sh"

[ "$(chroot_image_count)" = "2" ]
[ "$(chroot_image_name "$TEST_DIR/images/alpha.ext3")" = "alpha" ]
[ "$(chroot_mount_point "$TEST_DIR/images/alpha.ext3")" = "/tmp/alpha" ]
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

printf 'lib tests passed\n'
