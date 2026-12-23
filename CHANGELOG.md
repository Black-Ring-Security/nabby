# Changelog

## 1.1.7

- Import hosts from Tabby, OpenSSH config, common SSH JSON and CSV exports, or SSH address lists.
- Preserve a review step and keep external passwords and private keys out of imports.
- Make restore writes recoverable and choose which existing hosts to update.
- Add migration adapters for Termius, PuTTY, SecureCRT, and MobaXterm exports.
- Use the standard mobile keyboard mode in the terminal instead of triggering privacy or incognito keyboard behavior.
- Add Shift, Enter, and Backspace to the mobile terminal helper keys.
- Reduce host-search work during terminal output and other session updates.
- Keep background SSH sessions alive when the app task is removed, with a battery-optimization shortcut for Xiaomi and other aggressive OEMs.

## Unreleased

## 1.1.6

Play and GitHub release for version code 8. This build includes everything that landed after 1.1.5.

### Workspace and daily use

- Search saved connections, paste an SSH address, or resume a terminal from the hosts screen. The new tab sheet also opens SFTP and local sessions.
- Search terminal history with Ctrl+Shift+F, step through matches and review pastes that include a return.
- Navigate SFTP folders, filter and sort files, and cancel one transfer at a time. Save conflicts preserve the local draft.
- Review hosts, forwarded ports, startup commands and fingerprints before importing a backup or Tabby configuration.
- View public key fingerprints and preview the font, cursor and terminal colors together.
- Background notifications follow the selected language. App lock hides host names in disconnect alerts.
- Debug-signed release previews have a separate application ID. CI runs the disposable OpenSSH tests and checks both localized release notes.

### Other changes

- App lock: optional fingerprint / face / device PIN lock (Settings -> Security); the app is covered while sessions keep running
- Languages: localized UI (flutter gen-l10n) with English and Arabic, a System / English / Arabic setting and RTL support
- Encrypted key backup: Export backup can include private keys encrypted with a passphrase (PBKDF2-HMAC-SHA256 + AES-256-GCM); restore decrypts and merges
- Known hosts are stored per host-key type (rsa-sha2-* normalized to ssh-rsa), with conflict handling on restore
- Downloads stream into Download/Nabby on Android 10+ instead of asking every time

### Reliability

- Terminal: focus/IME follows the active tab, no double pop when closing the last tab, selection mode for copying without the keyboard, latch/paste/pinch fixes, cancellable key repeat
- Sessions: serialized connect/teardown with generation guards - no more leaked clients or teardown of a fresh reconnect
- SSH: host-key prompt fixes, socket cleanup on failure, auth timeout, re-prompt after a stale saved password, password-change support, clear errors for missing jump hosts
- SFTP: actions can no longer hit the wrong file, binary-safe editor with atomic saves, unique temp files, streamed saves to Download/Nabby, upload overwrite confirmation, dropped-connection detection
- Local Linux env: serialized install/uninstall, atomic rootfs swap, absolute symlinks, guest env sanitizing, off-main-thread hashing/extraction, .deb traversal and memory hardening
- Recover from malformed preferences at startup, report failed writes, and keep stored hosts, fingerprints and keys consistent. Android auto-backup is disabled.
- Hosts: quick connect respects saved hosts, guarded navigation, key/jump-host validation, password field semantics
- Android: reliable keepalive foreground service, notification permission flow, wake-lock lifetime, pre-Q download retry, symlink-safe chmod
- Backup: restore applies settings, merges profiles, clears dangling key ids, reports host-key conflicts
- Tests/CI: more session/profile/color-scheme tests, NDK install failures now fail CI, release tag must match pubspec, Play secret scoped to the upload step

## 1.1.5

- Play internal release for tester group with full release notes (en-US + ar)
- Includes Linux env no-root fixes from 1.1.3–1.1.4

## 1.1.4

- Fix proot `'… is not executable'`: re-apply +x on rootfs bins after extract/on launch
- Launch `/bin/bash` directly; set `PROOT_LOADER` / `PROOT_LOADER_32` explicitly
- No root required; SSH unchanged

## 1.1.3

- Ship proot/loader as `jniLibs` (`libproot.so`) so Android 10+ can exec them
- Set `PROOT_LOADER` + `useLegacyPackaging`; only the Ubuntu rootfs is downloaded
- Local Terminal uses `HOME=~` style prompt; SSH unchanged

## 1.1.2

- Linux env: extract Ubuntu with Dart archive (fixes busybox `Permission denied`)
- Store under `$HOME/linux`; show requirement checkmarks; resume partial downloads
- Play internal releases default to `completed` so testers get updates immediately
- SSH / SFTP sessions untouched

## 1.1.1

- Release workflow uploads the signed AAB to Google Play via Workload Identity (draft on internal by default)
- Play release notes (en-US + ar) upload automatically from `fastlane/metadata/android/*/changelogs/<versionCode>.txt`

## 1.1.0

- Local Terminal: embedded Termux-style shell on the phone (PTY + extra keys), without touching SSH sessions
- Linux env: one-tap Ubuntu login inside Nabby (`proot-distro login ubuntu` equivalent), with an on-demand installer for the embedded Ubuntu library
- SFTP now opens as a workspace tab (next to terminal tabs) and remembers the last folder per host, even after the app restarts
- Back button closes SFTP instead of navigating up a folder; an explicit Up button stays on the breadcrumb bar
- Terminal selection mode: select and copy text by long-press/drag without the keyboard resizing the screen. Copy / Select all / Done bar, plus a SEL key on the extra keys row
- Fixed SFTP connection and file-handle leaks on retry and failed transfers
- Downloads now go straight to `Download/Nabby` on Android 10+ instead of asking where to save every time, and large downloads stream to disk instead of being loaded into memory (Android 9 and older still use the system save dialog)

## 1.0.0

First release.

- SSH terminal with tabs, extra keys bar, pinch to zoom, copy/paste
- Password, private key and keyboard-interactive (2FA) authentication
- Ed25519 key generation, key import, Android Keystore storage
- Host key verification with known hosts
- Jump hosts, local / remote / SOCKS5 port forwarding
- SFTP file manager with text editor
- 192 Tabby color schemes, dark/light themes
- Import hosts from Tabby desktop, backup/restore
- Background sessions with notification and disconnect alerts
- Google Play in-app updates
