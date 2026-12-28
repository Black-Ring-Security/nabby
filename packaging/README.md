# Nabby — Linux packaging

Build the Linux release first:

```bash
flutter build linux --release
```

## Debian package (.deb)

```bash
packaging/build-deb.sh            # writes dist/nabby_<version>_amd64.deb
sudo apt install ./dist/nabby_<version>_amd64.deb
# launch from the application menu ("Nabby") or run: nabby
sudo apt remove nabby             # uninstall (your Nabby profile data in
                                  # ~/.local/share/com.blackringsecurity.nabby/ is kept)
```

The package installs the Flutter bundle to `/usr/lib/nabby`, a
`/usr/bin/nabby` symlink, the launcher at
`/usr/share/applications/nabby.desktop`, and icons under
`/usr/share/icons/hicolor/`.

## AppImage

```bash
packaging/build-appimage.sh       # stages dist/Nabby.AppDir (runnable as-is)
```

If `appimagetool` is on your PATH, the script also produces
`dist/Nabby-x86_64.AppImage`. Otherwise pass an official type-2 runtime:

```bash
APPIMAGE_RUNTIME=/path/to/runtime-x86_64 packaging/build-appimage.sh
./dist/Nabby-x86_64.AppImage      # portable; no installation needed
```

The AppImage payload relies on the host's GTK 3 stack (the same libraries
the release bundle links against); it is not a fully self-contained
GTK replacement.

## RPM (Fedora / openSUSE) — unofficial, untested there yet

```bash
packaging/rpm/build-rpm.sh        # writes dist/rpm/nabby-<version>.tar.gz
                                  # + dist/rpm/nabby-*.x86_64.rpm if rpmbuild exists
sudo dnf install ./dist/rpm/nabby-*.x86_64.rpm        # Fedora
sudo zypper install ./dist/rpm/nabby-*.x86_64.rpm     # openSUSE
sudo dnf remove nabby   # or: sudo zypper remove nabby
```

## Runtime dependencies

GTK 3, GLib/GIO, Epoxy (via libflutter_linux_gtk), and libsecret
(for secure credential storage through your desktop keyring).
