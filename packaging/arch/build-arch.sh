#!/usr/bin/env bash
# Build the Arch/Manjaro package (binary repackage of the Flutter bundle):
#   1. stage nabby-<pkgver>.tar.gz (same layout as the RPM source tarball),
#   2. compute its SHA-256 and substitute it into a working PKGBUILD copy,
#   3. if makepkg exists, build the package (nothing is installed).
# Without makepkg, the tarball + generated PKGBUILD are left in OUT_DIR
# with instructions. No network, no sudo.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
BUNDLE="$ROOT/build/linux/x64/release/bundle"
OUT_DIR="${OUT_DIR:-$ROOT/dist/arch}"
PUBSPEC_VERSION="$(sed -n 's/^version:[[:space:]]*//p' "$ROOT/pubspec.yaml" | head -1)"
PKGVER="${PUBSPEC_VERSION%%+*}"

if [[ ! -x "$BUNDLE/nabby" ]]; then
  echo "error: release bundle missing at $BUNDLE" >&2
  echo "run first: flutter build linux --release" >&2
  exit 1
fi

mkdir -p "$OUT_DIR"
STAGE="$(mktemp -d)"
trap 'rm -rf "$STAGE"' EXIT
pkgname_src="nabby-$PKGVER"
SRC="$STAGE/src/$pkgname_src"
mkdir -p "$SRC/icons"

cp "$BUNDLE/nabby" "$SRC/nabby"
cp -r "$BUNDLE/lib" "$BUNDLE/data" "$SRC/"
cp "$ROOT/LICENSE" "$SRC/LICENSE"
cp "$ROOT/packaging/nabby.desktop" "$SRC/nabby.desktop"
cp -r "$ROOT/packaging/icons/hicolor" "$SRC/icons/"

TARBALL="$OUT_DIR/$pkgname_src.tar.gz"
tar -czf "$TARBALL" -C "$STAGE/src" "$pkgname_src"
SHA="$(sha256sum "$TARBALL" | cut -d' ' -f1)"
echo "source tarball: $TARBALL ($(du -h "$TARBALL" | cut -f1)) sha256=$SHA"

WORK="$STAGE/work"
mkdir -p "$WORK"
cp "$TARBALL" "$WORK/"
sed "s/__SOURCE_SHA256__/$SHA/" "$ROOT/packaging/arch/PKGBUILD" > "$WORK/PKGBUILD"
cp "$WORK/PKGBUILD" "$OUT_DIR/PKGBUILD.generated"
echo "generated PKGBUILD (with real checksum): $OUT_DIR/PKGBUILD.generated"

if ! command -v makepkg >/dev/null; then
  cat <<EOF
makepkg not found - Arch package build skipped (nothing installed).
On Arch Linux or Manjaro:
  sudo pacman -S base-devel
  cp $OUT_DIR/PKGBUILD.generated PKGBUILD
  cp $TARBALL .
  makepkg -f
  sudo pacman -U nabby-$PKGVER-*.pkg.tar.zst
EOF
  exit 0
fi

# makepkg refuses to run as root; it is expected to run as the user.
(cd "$WORK" && makepkg -f)
cp "$WORK"/*.pkg.tar.zst "$OUT_DIR/"
echo "built: $OUT_DIR/$(basename "$WORK"/*.pkg.tar.zst)"
ls -lh "$OUT_DIR"/*.pkg.tar.zst
