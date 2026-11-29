#!/usr/bin/env bash
# Prints the build key: a hash of everything that decides what a build
# produces, i.e. the kernel version (kernel-version, comments and the
# epoch aside), scripts/build.sh and the runner image. Two builds with the
# same key produce the same kernel, so CI builds a key once: a PR's
# artifact is what main releases, and a PR whose key already has a release
# builds nothing.
#
#   scripts/build-key.sh [version]     version: default from kernel-version
set -euo pipefail
cd "$(dirname "$0")/.."
version=${1:-$(grep -v '^#' kernel-version | sed 's/^[0-9]*://' | head -1)}
runner=${RUNNER_IMAGE:-ubuntu-24.04-arm}
{ echo "version=$version"; echo "runner=$runner"; cat scripts/build.sh; } | sha256sum | cut -c1-16
