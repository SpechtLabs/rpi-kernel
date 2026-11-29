#!/usr/bin/env bash
# Prints the Debian version of the newest rpi-v8 kernel in Raspberry Pi OS's
# archive (the one linux-image-rpi-v8 depends on), e.g. 6.12.115-1+rpt1.
#
#   scripts/latest.sh [dist]      dist: bookworm (default)
set -euo pipefail
dist=${1:-bookworm}
curl -fsSL "http://archive.raspberrypi.com/debian/dists/${dist}/main/binary-arm64/Packages.gz" | gzip -dc |
    awk -v RS= '/^Package: linux-image-rpi-v8\n/' |
    sed -n 's/^Version: //p' | sed 's/^[0-9]*://' | sort -V | tail -1
