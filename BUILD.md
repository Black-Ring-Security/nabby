# Building Nabby for Linux

## Prerequisites

- Flutter (tested with 3.47.8 / Dart 3.13.7; the project requires
  Flutter >= 3.44.0, Dart >= 3.12.2 < 4.0.0)
- Linux desktop toolchain (Ubuntu/Debian names):

```bash
sudo apt install clang cmake ninja-build pkg-config libgtk-3-dev libsecret-1-dev
```

`libsecret-1-dev` is needed to build the secure-storage plugin;
at runtime only `libsecret-1-0` is required.

## Build the application

```bash
flutter build linux --release
# output: build/linux/x64/release/bundle/
```

## Build the Debian package

```bash
packaging/build-deb.sh
# output: dist/nabby_<version>_amd64.deb
```

Requires `dpkg-deb`. Override the output directory with `OUT_DIR=...`.

## Build the AppImage

```bash
packaging/build-appimage.sh
```

This stages `dist/Nabby.AppDir`. To produce the final AppImage either

- put `appimagetool` on your `PATH` (from the AppImage project's
  releases; the continuous `appimagetool-x86_64.AppImage` asset is
  15,133,176 bytes), or
- supply an official type-2 runtime (193,728 bytes):
  `APPIMAGE_RUNTIME=/path/to/runtime-x86_64 packaging/build-appimage.sh`
  (requires `mksquashfs` from `squashfs-tools`).

## Tests

```bash
flutter analyze
flutter test
tool/test_ssh.sh   # needs openssh-server: disposable loopback sshd on
                   # 127.0.0.1:2222 with temporary keys, cleaned up after
```
