# Nabby — Arch Linux / Manjaro packaging

Native Arch packaging for Nabby (x86_64), sharing the installation
layout with the Debian and RPM packages:

- `/usr/lib/nabby/` — application bundle (binary + Flutter libraries/assets)
- `/usr/bin/nabby` — launcher symlink
- `/usr/share/applications/nabby.desktop` — menu entry
- `/usr/share/icons/hicolor/<size>/apps/nabby.png` — icons
- `/usr/share/licenses/nabby/LICENSE` — license

## Build

```bash
flutter build linux --release
packaging/arch/build-arch.sh   # stages the source tarball + PKGBUILD;
                               # builds the package too if makepkg exists
```

Without `makepkg`, copy the generated `PKGBUILD` and tarball into a
build directory on Arch/Manjaro and run `makepkg -f` there.
Nothing is installed by the build script itself.

## Install / remove

```bash
sudo pacman -U nabby-<version>-<release>-x86_64.pkg.tar.zst
sudo pacman -R nabby
```

Removal deletes only the package files above. Your Nabby data in
`~/.local/share/com.blackringsecurity.nabby/` is kept.

## Dependencies

Runtime (mandatory, direct ELF linkage):
`gtk3`, `glib2`, `libepoxy`, `libsecret`.

Optional desktop integration:

- `xdg-desktop-portal` (+ a backend such as
  `xdg-desktop-portal-gtk`) — native file choosers.
- A Secret Service provider — `gnome-keyring` (GNOME) or `kwallet`
  (KDE) — required for saved passwords/keys to be retrievable;
  there is no plaintext fallback.

## Status

Built and launch-verified on Ubuntu 26.04 (same payload); the Arch
package itself has not yet been built or installed on Arch/Manjaro.
