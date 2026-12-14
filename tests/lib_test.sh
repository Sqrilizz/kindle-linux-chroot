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
export CHROOT_LOG="$TEST_DIR/run.log"
export CHROOT_KTERM_LOG="$TEST_DIR/kterm.log"
export CHROOT_LOCK="$TEST_DIR/run.lock"
export KTERM_ARGS_FILE="$TEST_DIR/kterm-args"
. "$REPOSITORY_DIR/kindle/linuxchroot/lib.sh"

[ "$(chroot_image_count)" = "2" ]
[ "$(chroot_image_name "$TEST_DIR/images/alpha.ext3")" = "alpha" ]
[ "$(chroot_mount_point "$TEST_DIR/images/alpha.ext3")" = "$TEST_DIR/mnt/alpha" ]
[ "$(chroot_image_at 1)" = "$TEST_DIR/images/alpha.ext3" ]
[ "$(chroot_image_at 2)" = "$TEST_DIR/images/beta.ext3" ]
[ "$(chroot_find_kterm)" = "$TEST_DIR/kterm" ]
if chroot_is_mounted "$TEST_DIR/mnt/alpha"; then
    exit 1
fi
if ! chroot_is_mounted /proc; then
    exit 1
fi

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

printf '%s\n' "$$" > "$CHROOT_LOCK"
: > "$KTERM_ARGS_FILE"
output=$(chroot_launch_start /mnt/us/documents/LinuxChroot.sh 2>&1)
case $output in
    *"already running"*) ;;
    *) exit 1 ;;
esac
[ ! -s "$KTERM_ARGS_FILE" ]
rm -rf "$CHROOT_LOCK"

printf '%s\n' "999999" > "$CHROOT_LOCK"
if chroot_running; then
    exit 1
fi
rm -f "$CHROOT_LOCK"

chroot_launch_start /mnt/us/documents/LinuxChroot.sh
chroot_wait=0
while [ ! -f "$KTERM_ARGS_FILE" ] && [ "$chroot_wait" -lt 50 ]; do
    sleep 0.1
    chroot_wait=$((chroot_wait + 1))
done
[ "$(cat "$KTERM_ARGS_FILE")" = "-e sh /mnt/us/documents/LinuxChroot.sh __run" ]
grep -q 'launch requested' "$CHROOT_LOG"

rm -f "$CHROOT_LOG"
printf '%s\n' "$$" > "$CHROOT_LOCK"
output=$(chroot_run "$TEST_DIR/images/alpha.ext3" 2>&1)
case $output in
    *"already running"*) ;;
    *) exit 1 ;;
esac
grep -q 'already running' "$CHROOT_LOG"
[ ! -d "$TEST_DIR/mnt/alpha" ]
rm -f "$CHROOT_LOCK"

cd "$REPOSITORY_DIR"
chroot_launch_start LinuxChroot.sh
chroot_wait=0
while [ "$(cat "$KTERM_ARGS_FILE" 2>/dev/null)" != "-e sh $REPOSITORY_DIR/LinuxChroot.sh __run" ] && [ "$chroot_wait" -lt 50 ]; do
    sleep 0.1
    chroot_wait=$((chroot_wait + 1))
done
[ "$(cat "$KTERM_ARGS_FILE")" = "-e sh $REPOSITORY_DIR/LinuxChroot.sh __run" ]

printf 'lib tests passed\n'
