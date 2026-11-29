#!/usr/bin/env bash
# Prints the Debian version to build: the argument, or kernel-version without
# comments and epoch (1:6.12.115-1+rpt1 -> 6.12.115-1+rpt1).
#
#   scripts/version.sh [version]
set -euo pipefail
cd "$(dirname "$0")/.."
if [ -n "${1:-}" ]; then echo "$1"; exit; fi
grep -v '^#' kernel-version | sed 's/^[0-9]*://' | head -1
