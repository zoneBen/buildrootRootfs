#!/usr/bin/env bash
#
# Configure (and optionally build) a Buildroot root filesystem.
#
# Usage:
#   board/rootfs/build.sh <arch> [profile] [--configure-only]
#
#   arch     arm64 or armv7
#   profile  base or qt5 (default: base)
#
# Environment:
#   O     output directory (default: <repo>/output/<arch>)
#   JOBS  parallel make jobs (default: nproc)
#
set -euo pipefail

ROOT_DIR="$(CDPATH= cd -- "$(dirname -- "$0")/../.." && pwd)"

ARCH="${1:-}"
PROFILE="${2:-base}"
CONFIGURE_ONLY=0
if [ "${3:-}" = "--configure-only" ]; then
	CONFIGURE_ONLY=1
fi

case "$ARCH" in
arm64) DEFCONFIG="rootfs_aarch64_defconfig" ;;
armv7) DEFCONFIG="rootfs_armv7_defconfig" ;;
*)
	echo "usage: $0 <arm64|armv7> [base|qt5] [--configure-only]" >&2
	exit 1
	;;
esac

OUT="${O:-$ROOT_DIR/output/$ARCH}"
case "$OUT" in
/*) ;;
*) OUT="$ROOT_DIR/$OUT" ;;
esac

FRAGMENT_DIR="$ROOT_DIR/board/rootfs/fragments"
BASE_FRAGMENT="$FRAGMENT_DIR/base.fragment"
PROFILE_FRAGMENT="$FRAGMENT_DIR/$PROFILE.fragment"

if [ "$PROFILE" != "base" ] && [ ! -f "$PROFILE_FRAGMENT" ]; then
	echo "error: unknown profile '$PROFILE' (missing $PROFILE_FRAGMENT)" >&2
	exit 1
fi

echo "==> Configuring $ARCH rootfs (profile: $PROFILE)"
make -C "$ROOT_DIR" O="$OUT" "$DEFCONFIG"

# Buildroot has no built-in defconfig fragment support. Merge each
# fragment by dropping existing assignments for the symbols it sets, then
# appending the fragment, and finally letting kconfig resolve everything
# with olddefconfig. Unlike support/kconfig/merge_config.sh this also
# works for symbols that only become visible once a parent option (e.g.
# BR2_PACKAGE_QT5) is enabled by the same fragment.
merge_fragment() {
	local fragment="$1" symbol symbols tmp
	symbols="$(sed -n \
		-e 's/^\(BR2_[A-Za-z0-9_]*\)=.*/\1/p' \
		-e 's/^# \(BR2_[A-Za-z0-9_]*\) is not set$/\1/p' \
		"$fragment")"
	tmp="$(mktemp "$OUT/.config.XXXXXX")"
	cp "$OUT/.config" "$tmp"
	for symbol in $symbols; do
		sed -i -e "/^${symbol}=/d" -e "/^# ${symbol} is not set\$/d" "$tmp"
	done
	cat "$fragment" >>"$tmp"
	mv "$tmp" "$OUT/.config"
}

merge_fragment "$BASE_FRAGMENT"
if [ "$PROFILE" != "base" ]; then
	merge_fragment "$PROFILE_FRAGMENT"
fi

make -C "$ROOT_DIR" O="$OUT" olddefconfig
cp "$OUT/.config" "$OUT/buildroot.config"

# Fail loudly if an option was silently dropped (e.g. unmet dependency).
grep -q '^BR2_PACKAGE_BASH=y$' "$OUT/.config" || {
	echo "error: base fragment options were not applied" >&2
	exit 1
}
if [ "$PROFILE" = "qt5" ]; then
	grep -q '^BR2_PACKAGE_QT5=y$' "$OUT/.config" || {
		echo "error: Qt5 is not enabled; check toolchain/dependencies" >&2
		exit 1
	}
	grep -q '^BR2_PACKAGE_QT5BASE_GUI=y$' "$OUT/.config" || {
		echo "error: qt5base GUI support is not enabled" >&2
		exit 1
	}
fi

echo "==> Configuration written to $OUT/.config"

if [ "$CONFIGURE_ONLY" -eq 1 ]; then
	exit 0
fi

echo "==> Building $ARCH rootfs"
make -C "$ROOT_DIR" O="$OUT" -j"${JOBS:-$(nproc)}"
