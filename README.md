<p align="center">
  <img src="fastlane/metadata/android/en-US/images/featureGraphic.png" alt="Nabby" width="720">
</p>

<p align="center">
  <b>Free, open source SSH terminal and SFTP file manager for Android.</b><br>
  By Black Ring Security · Inspired by the <a href="https://tabby.sh">Tabby</a> desktop terminal
</p>

<p align="center">
  <a href="https://github.com/Black-Ring-Security/nabby/actions/workflows/ci.yml"><img src="https://github.com/Black-Ring-Security/nabby/actions/workflows/ci.yml/badge.svg" alt="CI"></a>
  <a href="https://github.com/Black-Ring-Security/nabby/releases/latest"><img src="https://img.shields.io/github/v/release/Black-Ring-Security/nabby" alt="Release"></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-blue" alt="MIT"></a>
</p>

## Download

- **Google Play**: https://play.google.com/store/apps/details?id=com.blackringsecurity.nabby
- **APK**: [latest GitHub release](https://github.com/Black-Ring-Security/nabby/releases/latest)
- **Website**: https://black-ring-security.github.io/nabby/
- **Privacy policy**: https://black-ring-security.github.io/nabby/privacy.html

## Nabby for Linux (Beta)

A Linux desktop build (1.1.7+9 Beta 1) is available from
[GitHub Releases](https://github.com/Black-Ring-Security/nabby/releases)
as a Debian package and a portable AppImage. It is a testing
release: **Ubuntu 26.04 (x86_64) is the only verified platform** so
far, and Windows/macOS builds are not available. See
[LINUX_INSTALL.md](LINUX_INSTALL.md) for installation, uninstall,
first-launch and beta-testing guidance.

<p align="center">
  <img src="docs/assets/welcome.png" alt="Nabby home in dark mode with local shell, Ubuntu and SSH shortcuts" width="30%">
  <img src="docs/assets/hosts.png" alt="Grouped hosts with favorites and recent filters in light mode" width="30%">
  <img src="docs/assets/host-ar.png" alt="New host form in Arabic with right-to-left navigation" width="30%">
</p>

## Your first session

1. Enter `admin@web.example.net:2222` in the search field, replacing it with your own address. You can also choose **New host** or import a Tabby configuration.
2. Choose how to sign in. Leave the password blank to enter it when you connect. Check the server fingerprint against a trusted source before saving it.
3. Use **Back** to return to hosts while the tab stays open. Tap the session at the bottom to resume, or tap the folder icon on a host to open SFTP.

<p align="center">
  <img src="docs/assets/terminal.png" alt="Terminal with two matches in the scrollback" width="30%">
  <img src="docs/assets/files.png" alt="SFTP folder with a download in progress" width="30%">
  <img src="docs/assets/settings.png" alt="Appearance settings with a live terminal preview" width="30%">
</p>

## Features

**Terminal**: xterm-256color, multiple tabs (drag to reorder), title from the remote shell,
history search (Ctrl+Shift+F), pinch to zoom, copy/paste, multi-line paste warning, startup commands.
Extra keys bar: ESC, TAB, sticky CTRL/ALT, arrows (hold to repeat), HOME/END, PGUP/PGDN,
^C ^D ^Z ^L ^R, F1-F12.

**Local Terminal & Linux env**: run a Termux-style shell on the phone, or open an embedded
Ubuntu environment (`proot-distro login ubuntu`) with a **Linux env** button. The optional Ubuntu filesystem is
downloaded from GitHub into Nabby app storage.

**Authentication**: password, private keys (Ed25519 / RSA / ECDSA, OpenSSH or PEM,
encrypted or not), keyboard-interactive (2FA / OTP). Generate Ed25519 keys on the phone.

**Security**: passwords and keys encrypted with the Android Keystore. Host key verification
with known hosts (stored per host-key type) and a clear warning when a server key changes.
Optional app lock with fingerprint, face or device PIN; sessions keep running while the app
is locked. No advertising or analytics. See [privacy](PRIVACY_POLICY.md) for network and storage details.

**SFTP** opens in a tab and remembers the last folder. Search, sort, transfer,
cancel individual transfers, share, rename, move, change permissions, create files and
folders, and delete directories. The text editor keeps your draft if a remote edit
conflicts with yours.

**Networking**: jump hosts (ProxyJump chains), local / remote / dynamic SOCKS5 port
forwarding, keepalive, stays connected in the background with a "Disconnect all"
notification and alerts when a session drops.

**Look**: all 192 Tabby color schemes, per-host schemes, dark/light/system theme,
accent colors, font size, cursor style. English and Arabic UI (RTL), with a
System / English / Arabic language setting.

**Hosts**: groups, favorites, recent, color tags, quick connect (`user@host:port`),
import from Tabby, Nabby, Termius, PuTTY, SecureCRT, MobaXterm, OpenSSH, JSON,
CSV, or SSH address lists, and preview changes before applying a migration.

**Backups** contain readable host details, startup commands, port forwards, trusted
fingerprints and settings. Saved login passwords are excluded. If you include private
keys, only the keys and saved key passphrases are encrypted. Keep backups private.

## Build from source

Requirements: Flutter 3.44+ (stable), JDK 17+, Android SDK.

```bash
git clone https://github.com/Black-Ring-Security/nabby.git
cd nabby
flutter pub get
flutter run
```

To test an optimized APK in a checkout without signing credentials, use the explicit
preview flag. The preview uses the debug key, label **Nabby Preview** and package
`com.blackringsecurity.nabby.preview`. It has separate app data and can coexist
with the signed release.

```bash
ORG_GRADLE_PROJECT_allowDebugSigning=true flutter build apk --release
```

For distribution, configure the existing upload key in `android/key.properties`
as described in [PUBLISHING.md](PUBLISHING.md). Release commands require a complete
signing configuration. Never commit the keystore or its passwords.

```bash
flutter build apk --release
flutter build appbundle --release
```

### Android Studio

Install the **Flutter** and **Dart** plugins, open the project root folder (not `android/`),
then **Build → Flutter → Build App Bundle**.

## Tests

```bash
flutter analyze
flutter test
tool/test_ssh.sh
```

The last command uses OpenSSH server and client tools on Linux. It starts a disposable
server on `127.0.0.1:2222`, creates temporary keys and runs the SSH and SFTP tests,
including a loopback port forward on 18022. It cleans up on exit. The ordinary
Flutter test run skips this group when the test server is absent.

To regenerate the app previews with sample data, set `FLUTTER_ROOT` to the Flutter
SDK directory and `NABBY_ARABIC_FONT_DIR` to the directory containing
`NotoSansArabic-Regular.ttf` and `NotoSansArabic-Bold.ttf`. Run
`flutter test tool/render_screens.dart` and inspect `build/previews/`.

## Project layout

```
lib/
  models/        host profiles, port forwards, stored keys
  services/      SSH, local PTY, Linux env (Ubuntu/proot), storage, themes
  ui/            screens: hosts, terminal, SFTP, Linux env, keys, settings
android/         Kotlin foreground service + notifications + ABI helpers
assets/          color schemes, font, third-party licenses
fastlane/        Google Play / F-Droid store listing (en-US, ar)
docs/            website and privacy policy (GitHub Pages)
tool/            asset generators, CI secrets helper
```

## Releasing

Review [PUBLISHING.md](PUBLISHING.md) and the [release workflow](.github/workflows/release.yml)
before tagging. A matching version tag publishes signed artifacts to GitHub. When
Play credentials are configured, it can also distribute the bundle to internal
testers by default. Keep both localized changelogs in sync with the build number.

## Contributing

Issues and pull requests are welcome. See [CONTRIBUTING.md](CONTRIBUTING.md).
Report security vulnerabilities privately, as described in [SECURITY.md](SECURITY.md).

## License

[MIT](LICENSE) © 2026 Black Ring Security.

Nabby is not affiliated with or endorsed by the Tabby project.
Third-party notices: [NOTICE.md](NOTICE.md).
