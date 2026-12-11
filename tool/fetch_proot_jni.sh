#!/usr/bin/env bash
# Download Termux proot + deps into android/app/src/main/jniLibs as lib*.so
# so Android 10+ can exec them from nativeLibraryDir (W^X safe).
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
OUT="$ROOT/android/app/src/main/jniLibs"
POOL='https://packages.termux.dev/apt/termux-main'
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

need() { command -v "$1" >/dev/null || { echo "missing $1"; exit 1; }; }
need curl
need xz
need tar
need patchelf
need python3

# ABI mapping: android jniLibs dir → termux arch + deb paths
declare -A ARCH=(
  [arm64-v8a]=aarch64
  [armeabi-v7a]=arm
  [x86_64]=x86_64
)

declare -A DEB_PROOT=(
  [aarch64]=pool/main/p/proot/proot_5.1.107.105_aarch64.deb
  [arm]=pool/main/p/proot/proot_5.1.107.105_arm.deb
  [x86_64]=pool/main/p/proot/proot_5.1.107.105_x86_64.deb
)
declare -A DEB_TALLOC=(
  [aarch64]=pool/main/libt/libtalloc/libtalloc_2.5.0_aarch64.deb
  [arm]=pool/main/libt/libtalloc/libtalloc_2.5.0_arm.deb
  [x86_64]=pool/main/libt/libtalloc/libtalloc_2.5.0_x86_64.deb
)
declare -A DEB_SHMEM=(
  [aarch64]=pool/main/liba/libandroid-shmem/libandroid-shmem_0.7_aarch64.deb
  [arm]=pool/main/liba/libandroid-shmem/libandroid-shmem_0.7_arm.deb
  [x86_64]=pool/main/liba/libandroid-shmem/libandroid-shmem_0.7_x86_64.deb
)

extract_deb() {
  local deb="$1" dest="$2"
  python3 - "$deb" "$dest" <<'PY'
import sys
from pathlib import Path
deb = Path(sys.argv[1]).read_bytes()
dest = Path(sys.argv[2])
assert deb[:8] == b'!<arch>\n', 'not a deb'
off = 8
while off + 60 <= len(deb):
    hdr = deb[off:off+60]; off += 60
    name = hdr[:16].decode().strip()
    size = int(hdr[48:58])
    body = deb[off:off+size]; off += size + (size % 2)
    if name.startswith('data.tar'):
        tar_path = dest / ('data.tar.xz' if '.xz' in name else 'data.tar')
        tar_path.write_bytes(body)
        print(tar_path)
        break
else:
    raise SystemExit('data.tar not found')
PY
  local tarfile
  tarfile="$(ls "$dest"/data.tar* | head -1)"
  if [[ "$tarfile" == *.xz ]]; then
    xz -dc "$tarfile" | tar -x -C "$dest"
  else
    tar -xf "$tarfile" -C "$dest"
  fi
}

USR='data/data/com.termux/files/usr'

for jni in "${!ARCH[@]}"; do
  arch="${ARCH[$jni]}"
  echo "==> $jni ($arch)"
  work="$TMP/$jni"
  mkdir -p "$work" "$OUT/$jni"

  for kind in proot talloc shmem; do
    case $kind in
      proot) rel="${DEB_PROOT[$arch]}" ;;
      talloc) rel="${DEB_TALLOC[$arch]}" ;;
      shmem) rel="${DEB_SHMEM[$arch]}" ;;
    esac
    deb="$work/$kind.deb"
    curl -fsSL -o "$deb" "$POOL/$rel"
    mkdir -p "$work/$kind"
    extract_deb "$deb" "$work/$kind" >/dev/null
  done

  cp -L "$work/proot/$USR/bin/proot" "$OUT/$jni/libproot.so"
  cp -L "$work/proot/$USR/libexec/proot/loader" "$OUT/$jni/libproot-loader.so"
  if [[ -f "$work/proot/$USR/libexec/proot/loader32" ]]; then
    cp -L "$work/proot/$USR/libexec/proot/loader32" "$OUT/$jni/libproot-loader32.so"
  fi

  # libtalloc may be libtalloc.so.2
  talloc_src="$(find "$work/talloc/$USR/lib" -name 'libtalloc.so*' -type f | head -1)"
  cp -L "$talloc_src" "$OUT/$jni/libtalloc.so"

  shmem_src="$(find "$work/shmem/$USR/lib" -name 'libandroid-shmem.so*' -type f | head -1)"
  cp -L "$shmem_src" "$OUT/$jni/libandroid-shmem.so"

  # DT_NEEDED often wants libtalloc.so.2 — point at libtalloc.so beside us.
  patchelf --replace-needed libtalloc.so.2 libtalloc.so "$OUT/$jni/libproot.so" || true
  chmod 755 "$OUT/$jni"/*

  echo "    $(ls -la "$OUT/$jni")"
done

echo "Done → $OUT"
