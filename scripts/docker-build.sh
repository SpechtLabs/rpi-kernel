#!/usr/bin/env bash
# Builds the kernel the way CI does: scripts/build.sh inside debian:bookworm
# (Raspberry Pi OS's toolchain, gcc-12 and binutils 2.40), with ccache in
# .ccache/. Needs Docker on an arm64 host (an Apple Silicon Mac, an arm64
# Linux box, CI's ubuntu-24.04-arm); elsewhere Docker would emulate arm64,
# which works but takes hours.
#
#   scripts/docker-build.sh [version]      (mise run build [version])
#
# Output in out/ (see scripts/build.sh), the build key in out/build-key.
set -euo pipefail
cd "$(dirname "$0")/.."
version=$(scripts/version.sh "${1:-}")
image=${BUILD_IMAGE:-debian:bookworm}
mkdir -p .ccache
docker run --rm --platform linux/arm64 -v "$PWD:/w" -w /w \
    -e CC="ccache gcc" -e CCACHE_DIR=/w/.ccache -e CCACHE_BASEDIR=/w/work \
    -e CCACHE_COMPRESS=1 -e CCACHE_MAXSIZE=3G -e CCACHE_SLOPPINESS=time_macros \
    -e HOST_UID="$(id -u)" -e HOST_GID="$(id -g)" -e VERSION="$version" \
    "$image" bash -euc '
        apt-get update -qq
        DEBIAN_FRONTEND=noninteractive apt-get install -y -qq --no-install-recommends \
            build-essential bc bison flex libssl-dev libelf-dev dwarves cpio kmod dpkg-dev \
            xz-utils zstd rsync python3 quilt ccache curl ca-certificates >/dev/null
        ccache -z >/dev/null
        trap "chown -R \"$HOST_UID:$HOST_GID\" out work .ccache 2>/dev/null || true" EXIT
        scripts/build.sh "$VERSION"
        echo "## ccache"; ccache -s'
scripts/build-key.sh "$version" > out/build-key
echo "build key $(cat out/build-key)"
