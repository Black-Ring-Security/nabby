# Installing Nabby on Linux

## Debian package (recommended)

```bash
sudo apt install ./nabby_1.1.7+9_amd64.deb
```

Then launch **Nabby** from your application menu, or run `nabby` in a
terminal. The package installs:

- `/usr/lib/nabby/` — application bundle (binary + Flutter libraries/assets)
- `/usr/bin/nabby` — launcher symlink
- `/usr/share/applications/nabby.desktop` — menu entry
- `/usr/share/icons/hicolor/*/apps/nabby.png` — icons

Runtime dependencies: GTK 3 (`libgtk-3-0t64` on Ubuntu 26.04,
`libgtk-3-0` on older releases), GLib/GIO, Epoxy (`libepoxy0`), and
`libsecret-1-0` (desktop keyring integration for saved credentials).
`apt install` resolves these automatically from the package metadata.

### Removal

```bash
sudo apt remove nabby
```

Removal deletes the program files above. Your Nabby data is kept in
`~/.local/share/com.blackringsecurity.nabby/` (hosts, settings,
known-host fingerprints). Delete that directory manually only if you
also want to erase all Nabby data.

## AppImage

`dist/Nabby-x86_64.AppImage` (built by `packaging/build-appimage.sh`
with `appimagetool`; 12,745,208 bytes, SHA-256
`2403ef532986558fe6e448659af1ed2c30dd277934cd43a76724dd9c8fd58f14`)
runs portably with no installation:

```bash
./Nabby-x86_64.AppImage
# if your system has no FUSE: ./Nabby-x86_64.AppImage --appimage-extract-and-run
```

Verified launching on Ubuntu 26.04; other distributions are not yet
tested. The staged `dist/Nabby.AppDir` tree is also runnable directly
(`dist/Nabby.AppDir/AppRun`).

## Data locations

- Settings, hosts, keys metadata, known hosts:
  `~/.local/share/com.blackringsecurity.nabby/shared_preferences.json`
- Saved passwords and private keys: your desktop keyring (libsecret),
  never in the preferences file.
