#!/usr/bin/env bash
# Builds Raspberry Pi OS's rpi-v8 kernel (Pi 4, CM4, Pi 400, Pi 3) from
# Raspberry Pi's own Debian source package, with the config of their binary
# package and one change: 48-bit virtual addresses instead of 39.
#
#   scripts/build.sh <debian-version>     e.g. 6.12.115-1+rpt1
#
# Output in out/: rpi-kernel-va48.tar.gz and its .sha256 (the same names in
# every release; the tag says which version), with
#   boot/kernel8-va48.img          the kernel (arm64 Image)
#   boot/config-<kernelrelease>    the config it was built with
#   boot/System.map-<kernelrelease>
#   usr/lib/modules/<kernelrelease>/  the modules (stripped; usr/, since
#                                  /lib is a symlink to it on Debian)
# where <kernelrelease> carries the whole Debian version and ends in -va48,
# e.g. 6.12.115-1.rpt1-rpi-v8-va48: it installs next to the stock kernel
# (6.12.115+rpt-rpi-v8), and a rebuild of the same upstream version
# (-2+rpt1) gets its own module directory instead of replacing the running
# kernel's. Tools that read the flavour from the last dash (Debian's, and
# homelab's reboot check) see "va48".
set -euo pipefail

version=${1:?usage: build.sh <debian-version, e.g. 6.12.115-1+rpt1>}
upstream=${version%%-*}                  # 6.12.115
flavour=rpi-v8
stock_release="${upstream}+rpt-${flavour}"
revision=${version#*-}                   # 1+rpt1
localversion="-${revision//+/.}-${flavour}-va48"   # -1.rpt1-rpi-v8-va48
pool=${POOL:-http://archive.raspberrypi.com/debian/pool/main/l/linux}
root=$(pwd)
work="$root/work"
out="$root/out"
rm -rf "$work" "$out"
mkdir -p "$work" "$out/stage/boot"
cd "$work"

echo "::group::source package linux ${version}"
for f in "linux_${version}.dsc" "linux_${upstream}.orig.tar.xz" "linux_${version}.debian.tar.xz"; do
    curl -fsSLO "$pool/$f"
done
# Checks the files against the .dsc's checksums and applies Raspberry Pi's
# patches (debian/patches).
dpkg-source -x "linux_${version}.dsc" src
echo "::endgroup::"

echo "::group::stock config from linux-image-${stock_release}"
deb="linux-image-${stock_release}_${version}_arm64.deb"
curl -fsSLO "$pool/$deb"
dpkg-deb -x "$deb" stock
cp "stock/boot/config-${stock_release}" src/.config
echo "::endgroup::"

cd src
echo "::group::config"
# The one change. VA_BITS_48 needs four page-table levels with 4K pages; the
# Kconfig follows from it.
scripts/config --disable ARM64_VA_BITS_39 --enable ARM64_VA_BITS_48
# The release string comes from LOCALVERSION below, not the config; Debian's
# certificate paths don't exist outside its build.
scripts/config --set-str LOCALVERSION "" --disable LOCALVERSION_AUTO \
    --set-str SYSTEM_TRUSTED_KEYS "" --set-str SYSTEM_REVOCATION_KEYS ""
make olddefconfig
grep -qx 'CONFIG_ARM64_VA_BITS=48' .config || { echo "VA_BITS isn't 48 after olddefconfig" >&2; exit 1; }
# Everything else must match the stock config.
diff <(grep -E '^CONFIG_' "../stock/boot/config-${stock_release}" | sort) <(grep -E '^CONFIG_' .config | sort) || true
echo "::endgroup::"

release=$(make -s CC="${CC:-gcc}" LOCALVERSION="$localversion" kernelrelease)
echo "kernelrelease: $release"

echo "::group::build"
# CC from the environment lets CI put ccache in front (CC="ccache gcc"). The
# fixed timestamp keeps init/version.c, and so ccache's hits, the same on a
# rebuild of the same inputs.
make -j"$(nproc)" CC="${CC:-gcc}" LOCALVERSION="$localversion" \
    KBUILD_BUILD_USER=rpi-kernel KBUILD_BUILD_HOST=github \
    KBUILD_BUILD_TIMESTAMP="${KBUILD_BUILD_TIMESTAMP:-$(date -u -d @"$(stat -c %Y Makefile)")}" \
    Image modules
echo "::endgroup::"

echo "::group::package"
make -s LOCALVERSION="$localversion" INSTALL_MOD_PATH="$out/stage/usr" INSTALL_MOD_STRIP=1 modules_install
rm -f "$out/stage/usr/lib/modules/$release/build" "$out/stage/usr/lib/modules/$release/source"
cp arch/arm64/boot/Image "$out/stage/boot/kernel8-va48.img"
cp .config "$out/stage/boot/config-$release"
cp System.map "$out/stage/boot/System.map-$release"
cat > "$out/stage/boot/BUILD-INFO" <<INFO
kernelrelease: $release
debian-version: $version
source: $pool/linux_${version}.dsc
config: linux-image-${stock_release} ${version}, CONFIG_ARM64_VA_BITS_48=y
INFO
tar -C "$out/stage" --owner=0 --group=0 --numeric-owner -czf "$out/rpi-kernel-va48.tar.gz" boot usr
(cd "$out" && sha256sum rpi-kernel-va48.tar.gz > rpi-kernel-va48.tar.gz.sha256)
echo "$release" > "$out/kernelrelease"
echo "::endgroup::"
ls -la "$out"
