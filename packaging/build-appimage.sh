#!/usr/bin/env bash
# Stage a portable AppDir from the Flutter Linux release bundle and, when
# appimagetool (or a supplied AppImage runtime) is available, build
# Nabby-x86_64.AppImage from it.
#
# Staging always succeeds and is itself runnable (AppDir/AppRun).
# Building the final .AppImage needs one of:
#   * appimagetool on PATH (from the AppImage project's releases), or
#   * APPIMAGE_RUNTIME=/path/to/runtime-x86_64 (official type-2 runtime)
# No system packages are installed by this script.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BUNDLE="$ROOT/build/linux/x64/release/bundle"
OUT_DIR="${OUT_DIR:-$ROOT/dist}"
APPDIR="${APPDIR:-$OUT_DIR/Nabby.AppDir}"

if [[ ! -x "$BUNDLE/nabby" ]]; then
  echo "error: release bundle missing at $BUNDLE" >&2
  echo "run first: flutter build linux --release" >&2
  exit 1
fi

# This build targets x86_64 only. Fail fast on a wrong-arch bundle
# instead of silently staging an unrunnable AppDir.
if command -v readelf >/dev/null; then
  if ! readelf -h "$BUNDLE/nabby" 2>/dev/null | grep -q "Advanced Micro Devices X86-64"; then
    echo "error: $BUNDLE/nabby is not an x86_64 ELF binary" >&2
    exit 1
  fi
fi

case "$APPDIR" in
  *"/Nabby.AppDir") ;;
  *) echo "error: refusing APPDIR not ending in /Nabby.AppDir: $APPDIR" >&2; exit 1 ;;
esac
rm -rf "$APPDIR"
mkdir -p "$APPDIR/usr/share/nabby" \
         "$APPDIR/usr/bin" \
         "$APPDIR/usr/share/applications" \
         "$APPDIR/usr/share/icons/hicolor/512x512/apps" \
         "$APPDIR/usr/share/icons/hicolor/256x256/apps" \
         "$APPDIR/usr/share/icons/hicolor/128x128/apps"

cp "$BUNDLE/nabby" "$APPDIR/usr/share/nabby/nabby"
cp -r "$BUNDLE/lib" "$BUNDLE/data" "$APPDIR/usr/share/nabby/"
chmod +x "$APPDIR/usr/share/nabby/nabby"
ln -s ../share/nabby/nabby "$APPDIR/usr/bin/nabby"

cp "$ROOT/packaging/nabby.desktop" "$APPDIR/nabby.desktop"
cp "$ROOT/packaging/nabby.desktop" "$APPDIR/usr/share/applications/nabby.desktop"
cp "$ROOT/packaging/icons/hicolor/512x512/apps/nabby.png" \
   "$APPDIR/usr/share/icons/hicolor/512x512/apps/nabby.png"
cp "$ROOT/packaging/icons/hicolor/256x256/apps/nabby.png" \
   "$APPDIR/usr/share/icons/hicolor/256x256/apps/nabby.png"
cp "$ROOT/packaging/icons/hicolor/128x128/apps/nabby.png" \
   "$APPDIR/usr/share/icons/hicolor/128x128/apps/nabby.png"
ln -s "usr/share/icons/hicolor/512x512/apps/nabby.png" "$APPDIR/.DirIcon"

cat > "$APPDIR/AppRun" <<'EOF'
#!/bin/sh
DIR="${APPDIR:-$(dirname "$0")}"
# Bundled Flutter/plugin libraries resolve from the bundle lib dir
# (the binary also carries RUNPATH $ORIGIN/lib); GTK/GLib/libsecret
# intentionally come from the host system, never bundled here.
export LD_LIBRARY_PATH="$DIR/usr/share/nabby/lib${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
exec "$DIR/usr/share/nabby/nabby" "$@"
EOF
chmod +x "$APPDIR/AppRun"

# Fail fast if staging missed a required payload piece.
for required in \
    "$APPDIR/usr/share/nabby/nabby" \
    "$APPDIR/usr/share/nabby/lib/libflutter_linux_gtk.so" \
    "$APPDIR/usr/share/applications/nabby.desktop" \
    "$APPDIR/.DirIcon"; do
  [[ -e "$required" ]] || { echo "error: staged AppDir missing $required" >&2; exit 1; }
done
[[ -x "$APPDIR/usr/share/nabby/nabby" ]] || { echo "error: staged binary not executable" >&2; exit 1; }
[[ -d "$APPDIR/usr/share/nabby/data/flutter_assets" ]] || { echo "error: staged flutter_assets missing" >&2; exit 1; }

mkdir -p "$OUT_DIR"
OUT="$OUT_DIR/Nabby-x86_64.AppImage"

if command -v appimagetool >/dev/null; then
  ARCH=x86_64 appimagetool "$APPDIR" "$OUT"
  echo "built: $OUT ($(du -h "$OUT" | cut -f1))"
elif [[ -n "${APPIMAGE_RUNTIME:-}" && -f "${APPIMAGE_RUNTIME:-}" ]]; then
  # NOTE: the runtime-concat path is untested (the appimagetool path
  # above is the verified one); treat its output as experimental.
  command -v mksquashfs >/dev/null || { echo "error: mksquashfs not found" >&2; exit 1; }
  TMP_SQ="$(mktemp)"
  trap 'rm -f "$TMP_SQ"' EXIT
  mksquashfs "$APPDIR" "$TMP_SQ" -noappend -comp xz >/dev/null
  cat "$APPIMAGE_RUNTIME" "$TMP_SQ" > "$OUT"
  chmod +x "$OUT"
  echo "built (runtime concat): $OUT ($(du -h "$OUT" | cut -f1))"
else
  echo "AppDir staged at: $APPDIR (runnable via $APPDIR/AppRun)"
  echo "AppImage NOT built: install appimagetool (AppImage project releases)"
  echo "or supply an official type-2 runtime via APPIMAGE_RUNTIME, then rerun."
fi
