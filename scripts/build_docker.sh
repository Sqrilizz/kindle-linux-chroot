#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
REPO_DIR="$(dirname "$SCRIPT_DIR")"
IMAGE="kindle-linux-chroot-builder"
OWNER="${SUDO_UID:-$(id -u)}:${SUDO_GID:-$(id -g)}"

usage() {
    cat <<'USAGE'
Usage: build_docker.sh [build_rootfs.sh options]

Builds a Kindle rootfs image inside Docker. Arguments are passed to
build_rootfs.sh unchanged, for example:

  ./build_docker.sh --distro debian --size 1024
  ./build_docker.sh --distro alpine --size 256

Any --out directory must be inside the repository directory.
USAGE
}

command -v docker >/dev/null 2>&1 || {
    printf 'error: docker is not installed, see https://docs.docker.com/get-docker/\n' >&2
    exit 1
}

case ${1:-} in
    -h|--help)
        usage
        exit 0
        ;;
esac

printf 'Building container image %s\n' "$IMAGE"
docker build -t "$IMAGE" "$REPO_DIR"

printf 'Running the rootfs build\n'
if [ -t 0 ] && [ -t 1 ]; then
    docker run --rm -it --privileged -v "$REPO_DIR":/work -w /work "$IMAGE" "$@"
else
    docker run --rm --privileged -v "$REPO_DIR":/work -w /work "$IMAGE" "$@"
fi

docker run --rm -v "$REPO_DIR":/chown alpine \
    sh -c "find /chown -name '*.ext3' -exec chown '$OWNER' {} +" || true

printf 'Finished, images are in %s\n' "$REPO_DIR"
