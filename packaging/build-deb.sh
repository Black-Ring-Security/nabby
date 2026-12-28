#!/usr/bin/env bash
# Build the Debian package (.deb) from the Flutter Linux release bundle.
# Output: ${OUT_DIR:-<repo>/dist}/nabby_<version>_amd64.deb
# Does not install anything; dpkg-deb only packs the staging tree.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BUNDLE="$ROOT/build/linux/x64/release/bundle"
OUT_DIR="${OUT_DIR:-$ROOT/dist}"
VERSION="$(sed -n 's/^version:[[:space:]]*//p' "$ROOT/pubspec.yaml" | head -1)"

if [[ ! -x "$BUNDLE/nabby" ]]; then
  echo "error: release bundle missing at $BUNDLE" >&2
  echo "run first: flutter build linux --release" >&2
  exit 1
fi
command -v dpkg-deb >/dev/null || { echo "error: dpkg-deb not found" >&2; exit 1; }

STAGE="$(mktemp -d)"
trap 'rm -rf "$STAGE"' EXIT
PKG="$STAGE/pkg"
mkdir -p "$PKG/usr/lib/nabby" \
         "$PKG/usr/bin" \
         "$PKG/usr/share/applications" \
         "$PKG/usr/share/icons/hicolor/512x512/apps" \
         "$PKG/usr/share/icons/hicolor/256x256/apps" \
         "$PKG/DEBIAN"

cp "$BUNDLE/nabby" "$PKG/usr/lib/nabby/nabby"
cp -r "$BUNDLE/lib" "$BUNDLE/data" "$PKG/usr/lib/nabby/"
chmod +x "$PKG/usr/lib/nabby/nabby"
ln -s ../lib/nabby/nabby "$PKG/usr/bin/nabby"

cp "$ROOT/packaging/nabby.desktop" "$PKG/usr/share/applications/nabby.desktop"
cp "$ROOT/packaging/icons/hicolor/512x512/apps/nabby.png" \
   "$PKG/usr/share/icons/hicolor/512x512/apps/nabby.png"
cp "$ROOT/packaging/icons/hicolor/256x256/apps/nabby.png" \
   "$PKG/usr/share/icons/hicolor/256x256/apps/nabby.png"

SIZE_KIB="$(du -sk "$PKG/usr" | cut -f1)"
sed -e "s/^Version:.*/Version: $VERSION/" \
    -e "s/^Installed-Size:.*/Installed-Size: $SIZE_KIB/" \
    "$ROOT/packaging/debian/control" > "$PKG/DEBIAN/control"

mkdir -p "$OUT_DIR"
OUT="$OUT_DIR/nabby_${VERSION}_amd64.deb"
dpkg-deb --root-owner-group --build "$PKG" "$OUT"
echo "built: $OUT ($(du -h "$OUT" | cut -f1))"
