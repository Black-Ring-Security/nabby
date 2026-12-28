# Nabby 1.1.7+9 — Linux Desktop

First Linux desktop release of Nabby (same application version as the
Android 1.1.7 release), December 2026.

## Highlights

- **Native desktop shell**: fixed sidebar navigation (Hosts, SSH Keys,
  Settings) with a collapsible icon rail, open-session list with status,
  and keyboard shortcuts (`Ctrl+Alt+T` local terminal, `Ctrl+,` settings).
- **Desktop-aware UI**: Android-only controls (embedded proot Linux
  environment, battery/background-service settings, vibration and
  wakelock toggles, Play update checks, share actions) are hidden on
  desktop; the mobile extra-keys bar is off by default on desktop
  (existing saved preferences are preserved).
- **Responsive desktop layouts**: wider settings column on wide windows,
  full-width terminal and SFTP surfaces, minimum window size 800×600,
  desktop-bounded new-tab sheet.
- **Packaging**: Debian package (`.deb`) with menu launcher and icons,
  plus a staged AppDir for AppImage builds (see INSTALL.md).
- Secure credential storage uses the platform store: Android Keystore on
  Android, libsecret (your desktop keyring) on Linux. No plaintext
  fallback.

## Known limitations

- The `Nabby-x86_64.AppImage` artifact is built (12,745,208 bytes,
  SHA-256 `2403ef532986558fe6e448659af1ed2c30dd277934cd43a76724dd9c8fd58f14`)
  with the official `appimagetool` (checksum-verified download,
  15,133,176 bytes) and launch-verified on Ubuntu 26.04.
- The `.deb` is the recommended install format today. The AppImage
  payload relies on the host GTK 3 stack.
- Remote shells with heavy line editors (e.g. ble.sh) may discard
  input typed ahead while a foreground command is interrupted with
  Ctrl+C — this is remote-shell behavior seen with any SSH client.
