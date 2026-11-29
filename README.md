# rpi-kernel

Raspberry Pi OS's `rpi-v8` kernel (Pi 4, CM4, Pi 400, Pi 3), rebuilt with one change:
48-bit virtual addresses (`CONFIG_ARM64_VA_BITS_48`) instead of 39.

## Why

The stock `rpi-v8` kernel gives a process a 39-bit (512 GiB) address space. Google's tcmalloc
assumes 48 bits and reserves address ranges above that, so everything built with it aborts at
start on a Pi 4 or CM4:

```text
MmapAligned() failed - unable to allocate with tag (hint=0xf9fc0000000, size=1073741824, ...)
Note: the allocation may have failed because TCMalloc assumes a 48-bit virtual address space size
```

Envoy is the prominent case: Envoy Gateway's data plane and Cilium's L7 proxy (cilium-envoy,
[cilium/proxy#1027](https://github.com/cilium/proxy/issues/1027)). The Pi 5 kernel
(`rpi-2712`) already has 47 bits and runs them.

## What a release contains

`rpi-kernel-va48.tar.gz` and its `.sha256`, the same names in every release (the tag names
the version, `v6.12.115-1-rpt1` for Debian `6.12.115-1+rpt1`). Its `<kernelrelease>` carries
the whole Debian version and ends in `-va48` (`6.12.115-1.rpt1-rpi-v8-va48`): it installs next
to the stock kernel (`6.12.115+rpt-rpi-v8`), and a rebuild of the same upstream version gets
its own module directory.

| Path | What |
|---|---|
| `boot/kernel8-va48.img` | the kernel; copy to `/boot/firmware/` and set `kernel=kernel8-va48.img` in `config.txt` |
| `boot/config-<kernelrelease>`, `boot/System.map-<kernelrelease>` | its config and symbols |
| `boot/BUILD-INFO` | versions and source |
| `usr/lib/modules/<kernelrelease>/` | the modules (`/lib` is a symlink to `usr/lib` on bookworm) |

Never extract the tarball into `/` directly. Unpack it somewhere else and copy the two paths.
The device trees and overlays stay the stock ones that `raspi-firmware` installs for the same
kernel version. The kernel needs no initramfs to mount an SD, eMMC or NVMe root by `PARTUUID`.

## Build it yourself

Everything is a [mise](https://mise.jdx.dev) task, and CI runs the same tasks:

| Task | What |
|---|---|
| `mise run build [version]` | build in `debian:bookworm` via Docker into `out/`, with ccache in `.ccache/`; needs an arm64 host (Apple Silicon, arm64 Linux) |
| `mise run version`, `mise run latest` | the version `kernel-version` names, the newest in the archive |
| `mise run build-key [version]` | the build key CI uses to build each input once |
| `mise run lint` | shellcheck and actionlint |
| `mise run plan <event>`, `mise run release` | CI's decision step and release (need `gh`) |

## How it's built

[`scripts/build.sh`](scripts/build.sh) takes Raspberry Pi's own Debian source package
(`linux_<version>.dsc` from `archive.raspberrypi.com`, with its patches), the config from
their binary package `linux-image-<version>+rpt-rpi-v8`, changes only the VA bits (and the
Debian-only certificate paths), and builds `Image` and the modules. The build log shows the
config diff against stock.

GitHub Actions builds it on a native arm64 runner, inside `debian:bookworm` so the toolchain
(gcc-12, binutils 2.40) is the one Raspberry Pi builds its kernel packages with
([`.github/workflows/build.yml`](.github/workflows/build.yml)).

## CI

A build takes long on a 4-core runner, so each distinct build runs once. Its key
([`scripts/build-key.sh`](scripts/build-key.sh)) hashes what decides the output: the kernel
version, `scripts/build.sh` and the build image.

| Event | What runs |
|---|---|
| pull request | builds the key as the PR's check and keeps the result as the artifact `kernel-<key>` (30 days); builds nothing when a release already carries the key (an Actions bump, a README change) |
| push to `main` | releases the version if it has no release yet, from the PR's artifact for the key; builds only when there is none (a direct push, an expired artifact). A released version whose build changed takes the PR's artifact; `main` never rebuilds a released version |
| manual run | builds a version and releases it, replacing an existing release |

Each release carries its key as the asset `build-key`. ccache keeps object files between
builds: a PR reuses its own across re-runs and rebases, and every PR can restore the newest
cache `main` saved. GitHub scopes a PR's cache to that PR, so a new PR starts from `main`'s,
which exists only once `main` itself has built.

CI runs only `mise run` tasks, apart from GitHub's cache and artifact actions. `mise run lint`
(shellcheck on `scripts/`, actionlint with shellcheck on every workflow `run:` block) runs on
every PR and push ([`.github/workflows/lint.yml`](.github/workflows/lint.yml)); tool versions
are pinned in [`mise.toml`](mise.toml).

## Staying current

[`kernel-version`](kernel-version) names the kernel to build: the version of Raspberry Pi
OS's `linux-image-rpi-v8` metapackage. Renovate watches that package in the archive (`deb`
datasource) and opens a PR when it moves. The PR builds the new kernel as its check and
Renovate merges it once that passes; the push to `main` builds it again and publishes the
release. Consumers pin a release; [SpechtLabs/homelab](https://github.com/SpechtLabs/homelab)
lets Renovate bump its pin (`rpi_kernel_va48_version`) and Buckle rolls it out.
[`scripts/latest.sh`](scripts/latest.sh) prints the archive's newest version by hand.

## Licence

The kernel is GPL-2.0, built from the unmodified source named in each release. The scripts here
are MIT.
