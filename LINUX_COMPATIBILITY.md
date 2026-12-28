# Linux compatibility

## Tested environment (verified)

- Ubuntu 26.04.1 LTS (Resolute), x86_64, GNOME on Wayland
  (the app also runs under XWayland via `GDK_BACKEND=x11`)
- Flutter 3.47.8 / Dart 3.13.7, GCC 15, Clang 21, CMake 4.2.3,
  Ninja 1.13.2, GTK 3.24.52
- Window sizes verified: 800×600 (minimum, enforced), 1024×768,
  1280×720 (default), 1366×768, 1440×900, 1920×1080
- Light and dark themes verified from the selected user preference
- Debian package installed and removed for real on this system;
  AppImage built and launch-verified; SSH/SFTP loopback integration
  tests pass (see `packaging/TESTING.md`)

Everything below for other distributions is **theoretical** unless
marked otherwise. Nabby for Linux is a testing release: do not
treat untested distributions as supported.

## Runtime dependencies (all distributions)

The bundle links these system libraries directly; they are never
bundled (GTK/GLib/libsecret must come from the host):

| Library | Role |
|---|---|
| `libgtk-3.so.0`, `libgdk-3.so.0` | GTK 3 window/widget toolkit |
| `libglib-2.0.so.0`, `libgio-2.0.so.0`, `libgobject-2.0.so.0` | GLib core/GIO |
| `libepoxy.so.0` | GL bindings used by `libflutter_linux_gtk` |
| `libsecret-1.so.0` | Secret Service client (saved credentials) |

The runner binary needs at most `GLIBC_2.34` symbols and the bundled
Flutter engine at most `GLIBC_2.18`, so glibc >= 2.34 distros
satisfy the binary floor in principle (still untested outside
Ubuntu 26.04).

Desktop integration additionally uses, when present:

- a **Secret Service provider** for saved passwords/keys
  (GNOME Keyring on GNOME, KWallet on KDE) — without one, credential
  storage fails with an error; there is no plaintext fallback;
- **xdg-desktop-portal** (+ the backend matching your desktop:
  `xdg-desktop-portal-gtk`, `-gnome`, `-kde`, `-lxqt`, …) for native
  file choosers; without a portal the file picker degrades.

## Per-distribution matrix

Package names below are the names to install/depend on per family;
install formats are the verified/expected route per family.
"Classification" follows the project convention: VERIFIED only where
actually tested end-to-end on that distribution.

| Distribution | Native format | GTK / GLib / Epoxy / libsecret packages | Classification |
|---|---|---|---|
| Ubuntu 26.04 | DEB (+ AppImage) | `libgtk-3-0t64`, `libglib2.0-0t64`, `libepoxy0`, `libsecret-1-0` | **VERIFIED** |
| Debian 13 | DEB (+ AppImage) | same t64 names as Ubuntu 26.04 | THEORETICAL — deb format and names match; not yet installed/tested there |
| Linux Mint 22.x | DEB (+ AppImage) | `libgtk-3-0`, `libglib2.0-0`, `libepoxy0`, `libsecret-1-0` (Ubuntu 24.04 base names) | THEORETICAL — Ubuntu-family deb should apply; untested |
| Fedora 42/43 | RPM (+ AppImage) | `gtk3`, `glib2`, `libepoxy`, `libsecret` | THEORETICAL — spec written for Fedora macros; no RPM built or installed there yet |
| openSUSE Leap/Tumbleweed | RPM (+ AppImage) | `libgtk-3-0`, `libglib-2_0-0`, `libepoxy0`, `libsecret-1-0` | THEORETICAL — spec has SUSE branch; untested there |
| Arch Linux | PKGBUILD (+ AppImage) | `gtk3`, `glib2`, `libepoxy`, `libsecret` (verified present in official repos) | THEORETICAL — PKGBUILD prepared, never built with makepkg yet |
| Manjaro | PKGBUILD (+ AppImage) | same names as Arch | THEORETICAL — Arch-based; untested |

AppImage (x86_64) needs host GTK 3 + libsecret on every distribution
above, plus FUSE for direct execution
(`./Nabby-x86_64.AppImage --appimage-extract-and-run` works without
FUSE). ARM64 builds do not exist yet.

## Notes and known limitations

- Saved passwords/keys live in your desktop keyring via libsecret
  and therefore require an unlocked keyring / Secret Service at
  login. There is no plaintext fallback.
- Remote shells using heavyweight line editors (e.g. ble.sh) may
  discard input typed ahead while a foreground command is
  interrupted with Ctrl+C. This is remote-shell behavior observed
  with any SSH client, not a Nabby defect.
- The AppImage artifact is built with the official `appimagetool`
  (15,133,176 bytes, SHA-256 verified against the publisher's
  digest) and launch-verified on Ubuntu 26.04 only; other
  distributions are untested. See BUILD.md / packaging/TESTING.md.
- Windows/macOS builds are not part of this release.
- See `packaging/TESTING.md` for the repeatable test checklist and
  which parts can run in containers vs. a real desktop session.
