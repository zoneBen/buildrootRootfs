# Generic Buildroot root filesystems

This directory contains the configuration used to produce generic
ARM64 (aarch64) and ARMv7 (eabihf) root filesystem images, built by
[`.github/workflows/build-rootfs.yml`](../../.github/workflows/build-rootfs.yml).

Only the root filesystem is built — no kernel or bootloader — so the
images can be dropped onto any board with a matching kernel.

## Layout

| Path | Purpose |
|------|---------|
| `configs/rootfs_aarch64_defconfig` | Architecture, toolchain, image settings for ARM64 |
| `configs/rootfs_armv7_defconfig` | Architecture, toolchain, image settings for ARMv7 |
| `board/rootfs/fragments/base.fragment` | Common userspace tools (bash, OpenSSH, Python 3, ...) |
| `board/rootfs/fragments/qt5.fragment` | Qt 5 GUI stack on linuxfb + QML/Quick |
| `board/rootfs/overlay/` | Files copied into every image (Qt environment defaults) |
| `board/rootfs/build.sh` | Configure/build helper used locally and in CI |

Both defconfigs use Bootlin's prebuilt glibc toolchain, which keeps CI
fast (no toolchain bootstrap) and provides the C++, wchar, NPTL and
shared-library support that Qt needs.

## Local build

```sh
# Base image (common tools only)
board/rootfs/build.sh arm64
board/rootfs/build.sh armv7

# Qt 5 image
board/rootfs/build.sh arm64 qt5
board/rootfs/build.sh armv7 qt5

# Regenerate the configuration only (e.g. before make menuconfig)
board/rootfs/build.sh arm64 qt5 --configure-only
make O=output/arm64 menuconfig
```

Artifacts are written to `output/<arch>/images/`:

- `rootfs.tar.gz`
- `rootfs.ext4` (ext4, 512 MiB, symlink to `rootfs.ext2`)

`output/<arch>/buildroot.config` keeps a copy of the fully resolved
configuration for reference.

Override the output directory with `O=`, and the job count with `JOBS=`:

```sh
O=/tmp/rootfs-arm64 JOBS=8 board/rootfs/build.sh arm64 qt5
```

## Adding software

Buildroot has no native defconfig-fragment mechanism, so the build
script appends fragment files to `.config` and runs `make olddefconfig`.
To add a package, put its `BR2_PACKAGE_*` line in the appropriate
fragment (or create a new profile under `board/rootfs/fragments/`), then
run the configure-only command and inspect `.config` to confirm the
option survived dependency resolution.

## CI usage

- Pushes to `main` touching this directory, the defconfigs or the
  workflow build the **base** profile for **both** architectures.
- `workflow_dispatch` lets you pick the profile (`base` / `qt5`) and the
  architecture (`all` / `arm64` / `armv7`).
- Each run uploads `rootfs-<arch>-<profile>` (tarball, ext4 image and
  the resolved `.config`) and verifies the image by running its BusyBox
  through `qemu-user`; Qt builds additionally compile and run a small
  QtCore program against the produced sysroot.

Qt 5 is used for CI speed and a small dependency footprint. Qt 6 is
also available in this Buildroot tree; create a `qt6.fragment` with
`BR2_PACKAGE_QT6=y` and the desired `BR2_PACKAGE_QT6BASE_*` options if
you prefer it.
