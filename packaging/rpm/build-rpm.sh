#!/usr/bin/env bash
# Build the Nabby RPM repackage:
#   1. stage the Flutter release bundle + packaging assets into
#      nabby-<upstream>.tar.gz (always; no network, no sudo),
#   2. if rpmbuild is available, build the binary RPM from
#      packaging/rpm/nabby.spec and copy it to OUT_DIR.
# Without rpmbuild the tarball is still produced and the exact
# commands to finish the build on Fedora/openSUSE are printed.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
BUNDLE="$ROOT/build/linux/x64/release/bundle"
OUT_DIR="${OUT_DIR:-$ROOT/dist/rpm}"
PUBSPEC_VERSION="$(sed -n 's/^version:[[:space:]]*//p' "$ROOT/pubspec.yaml" | head -1)"
RPM_VERSION="${PUBSPEC_VERSION%%+*}"

if [[ ! -x "$BUNDLE/nabby" ]]; then
  echo "error: release bundle missing at $BUNDLE" >&2
  echo "run first: flutter build linux --release" >&2
  exit 1
fi

mkdir -p "$OUT_DIR"
STAGE="$(mktemp -d)"
trap 'rm -rf "$STAGE"' EXIT
SRC="$STAGE/nabby-$RPM_VERSION"
mkdir -p "$SRC/icons"

cp "$BUNDLE/nabby" "$SRC/nabby"
cp -r "$BUNDLE/lib" "$BUNDLE/data" "$SRC/"
cp "$ROOT/LICENSE" "$SRC/LICENSE"
cp "$ROOT/packaging/nabby.desktop" "$SRC/nabby.desktop"
cp -r "$ROOT/packaging/icons/hicolor" "$SRC/icons/"

TARBALL="$OUT_DIR/nabby-$RPM_VERSION.tar.gz"
tar -czf "$TARBALL" -C "$STAGE" "nabby-$RPM_VERSION"
echo "source tarball: $TARBALL ($(du -h "$TARBALL" | cut -f1))"

if ! command -v rpmbuild >/dev/null; then
  cat <<EOF
rpmbuild not found - RPM build skipped (nothing installed).
To build the binary RPM on Fedora or openSUSE:
  sudo dnf install rpm-build      # Fedora
  sudo zypper install rpm-build   # openSUSE
  OUT_DIR=$OUT_DIR $0             # rerun this script
EOF
  exit 0
fi

TOP="$STAGE/top"
mkdir -p "$TOP"/{BUILD,RPMS,SOURCES,SPECS,SRPMS}
cp "$TARBALL" "$TOP/SOURCES/"
rpmbuild -bb \
  --define "_topdir $TOP" \
  "$ROOT/packaging/rpm/nabby.spec"
cp "$TOP"/RPMS/x86_64/nabby-*.rpm "$OUT_DIR/"
echo "built: $OUT_DIR/nabby-${RPM_VERSION}-*.rpm"
ls -lh "$OUT_DIR"/*.rpm
