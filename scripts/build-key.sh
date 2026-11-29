#!/usr/bin/env bash
# Prints the build key: a hash of everything that decides what a build
# produces, i.e. the kernel version, the build scripts (build.sh, and
# docker-build.sh with its container and packages) and the build image. Two
# builds with the same key produce the same kernel, so CI builds a key once:
# a PR's artifact is what main releases, and a PR whose key a release or an
# artifact already has builds nothing.
#
#   scripts/build-key.sh [version]      (mise run build-key [version])
set -euo pipefail
cd "$(dirname "$0")/.."
version=$(scripts/version.sh "${1:-}")
image=${BUILD_IMAGE:-debian:bookworm}
{ echo "version=$version"; echo "image=$image"; cat scripts/build.sh scripts/docker-build.sh; } | sha256sum | cut -c1-16
