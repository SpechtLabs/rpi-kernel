#!/usr/bin/env bash
# Publishes out/ (a build, or a PR's artifact unpacked there) as the release
# for its version, or replaces the assets of an existing one. Needs gh and
# GH_TOKEN with contents: write.
#
#   scripts/release.sh [version]      (mise run release [version])
set -euo pipefail
cd "$(dirname "$0")/.."
repo=${GITHUB_REPOSITORY:-SpechtLabs/rpi-kernel}
v=$(scripts/version.sh "${1:-}")
tag="v${v//+/-}"
(cd out && sha256sum -c rpi-kernel-va48.tar.gz.sha256)
rel=$(cat out/kernelrelease)
key=$(cat out/build-key)
info=$(cat out/stage/boot/BUILD-INFO)
pool=http://archive.raspberrypi.com/debian/pool/main/l/linux
notes="Raspberry Pi OS kernel \`$rel\` (Debian \`$v\`), the stock \`rpi-v8\` config with \`CONFIG_ARM64_VA_BITS_48=y\`.

\`\`\`
$info
build-key: $key
\`\`\`

Source: Raspberry Pi's Debian source package, [linux_$v.dsc]($pool/linux_$v.dsc), unchanged."
assets=(out/rpi-kernel-va48.tar.gz out/rpi-kernel-va48.tar.gz.sha256 out/build-key)
if gh release view "$tag" -R "$repo" >/dev/null 2>&1; then
    gh release upload "$tag" -R "$repo" "${assets[@]}" --clobber
    gh release edit "$tag" -R "$repo" --notes "$notes"
else
    gh release create "$tag" -R "$repo" "${assets[@]}" --title "$v (va48)" --notes "$notes"
fi
echo "released $tag ($rel, key $key)"
