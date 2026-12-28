# Nabby for Linux — Install & Beta Testing Guide

## 1. About Nabby Linux

Nabby is a free, open source SSH terminal and SFTP file manager.
This document covers **Nabby Linux Desktop 1.1.7+9 Beta 1**, the first
public testing release of the Linux desktop edition.

Beta status: this is a pre-release build intended for testing on
real machines. The core SSH/SFTP/terminal functionality is proven
by automated integration tests, but everyday desktop use (window
management feel, file pickers, keyring prompts) has only been
smoke-tested so far. Please report anything that feels wrong —
see [Beta testing plan](#9-beta-testing-plan) below.

**Currently verified platform: Ubuntu 26.04 LTS (64-bit, x86_64).**
Other distributions are not yet verified (see
[Compatibility statement](#10-compatibility-statement)).

## 2. Download

The GitHub Beta release attaches four files:

| File | What it is | Who should use it |
|---|---|---|
| `nabby_1.1.7+9_amd64.deb` | Debian package | **Most Ubuntu/Debian users — start here** |
| `Nabby-x86_64.AppImage` | Portable AppImage | Anyone who prefers no installation, or a quick try-out |
| `nabby-1.1.7.tar.gz` | Source bundle tarball | Developers building RPM/Arch packages on their own machines (not a user installer) |
| `SHA256SUMS` | Checksums of the three files above | Everyone — verify your download with it |

Verify what you downloaded first:

```bash
sha256sum -c SHA256SUMS
```

## 3. System requirements

Verified requirements (Ubuntu 26.04 desktop):

- 64-bit x86_64 CPU (ARM64 builds do not exist yet)
- GTK 3 runtime libraries, GLib/GIO, Epoxy and libsecret — the
  `.deb` declares them (`libgtk-3-0t64`, `libglib2.0-0t64`,
  `libepoxy0`, `libsecret-1-0` on Ubuntu 26.04;
  `libgtk-3-0`/`libglib2.0-0` on older releases) and `apt` installs
  them automatically
- For saved passwords/keys: a Secret Service provider such as
  GNOME Keyring (installed by default on Ubuntu/GNOME) left unlocked
- For the AppImage: a working FUSE installation for direct execution
  (standard on Ubuntu desktop), or use
  `--appimage-extract-and-run` (below) where FUSE is unavailable

## 4. Installation instructions

### A. Ubuntu/Debian — DEB package (recommended)

```bash
sudo apt install ./nabby_1.1.7+9_amd64.deb
```

Then launch **Nabby** from your applications menu, or run `nabby`
in a terminal. To verify the package before installing:

```bash
dpkg-deb --info nabby_1.1.7+9_amd64.deb
```

### B. AppImage (portable)

```bash
chmod +x Nabby-x86_64.AppImage
./Nabby-x86_64.AppImage
# If direct execution fails because FUSE is unavailable:
./Nabby-x86_64.AppImage --appimage-extract-and-run
```

No installation and no administrator rights are needed. The
AppImage uses your system's GTK 3 libraries (it does not bundle
GTK), so it needs the same runtime libraries as the DEB.

### C. Source archive (`nabby-1.1.7.tar.gz`)

This file is **not** a user installer. It is the prebuilt application
bundle used as the payload for the RPM and Arch packages in this
repository (`packaging/rpm/`, `packaging/arch/`). Building those
packages requires a Fedora/openSUSE or Arch/Manjaro machine with
their native tools (`rpm-build` / `makepkg`); see `BUILD.md` in the
repository. End users should use the DEB or the AppImage.

## 5. First launch

- The app opens on the **Hosts** screen (sidebar on the left in the
  desktop layout). Use **New host** (or type `user@host:port` into
  the search field) to create your first connection. The same
  screen offers a **Local Terminal** that opens a shell on this
  machine (`$SHELL`).
- **SSH hosts:** fill in name, host, port, username and authentication
  (password, private key, or keyboard-interactive/2FA). Leave the
  password blank to be asked at connect time. Always check the
  server fingerprint shown on first connect against a trusted source.
- **SSH keys:** the key icon (sidebar → SSH Keys) manages keys:
  generate a new Ed25519 key on-device, import an existing private
  key file, copy/share the public key, rename or delete entries.
  Private keys are stored encrypted (see below), never as plain files.
- **SFTP:** open a host's SFTP view (folder icon / terminal menu) to
  browse the server, upload and download files, rename/move, change
  permissions, and edit text files. Downloads to this computer land
  in your system's Downloads folder (`~/Downloads` by default).
- **Secure credential storage:** saved passwords and private keys
  are kept in your **desktop keyring** via libsecret (GNOME Keyring
  on Ubuntu/GNOME, KWallet on KDE). Nabby never writes them to its
  settings file and has no plaintext fallback: if no keyring is
  available/unlocked, saving credentials will fail with an error.
- **Known limitations:** see the beta notes in `RELEASE_NOTES.md`
  and the checklist in section 9.

## 6. Application paths and storage locations

System-wide paths installed by the DEB (AppImage: same layout under
its mount point):

| What | Path |
|---|---|
| Executable | `/usr/bin/nabby` → `/usr/lib/nabby/nabby` |
| Application libraries & assets | `/usr/lib/nabby/lib/`, `/usr/lib/nabby/data/` |
| Desktop launcher | `/usr/share/applications/nabby.desktop` |
| Icons | `/usr/share/icons/hicolor/256x256/apps/nabby.png`, `/usr/share/icons/hicolor/512x512/apps/nabby.png` (AppImage also ships 128×128) |
| License | `/usr/share/licenses/nabby/LICENSE` (RPM/Arch packages; the DEB ships license texts inside the app bundle data instead) |

Per-user paths (created on first launch, never touched by install
or removal of the package):

| What | Path |
|---|---|
| Settings, host profiles, key metadata, known-host fingerprints | `~/.local/share/com.blackringsecurity.nabby/shared_preferences.json` |
| Saved passwords & private key material | Your desktop keyring (Secret Service via libsecret) — managed by the OS (`gnome-keyring`/`kwallet`), not a Nabby file |
| Files downloaded from SFTP servers | Your XDG Downloads directory (`~/Downloads` unless you moved it) |
| Temporary SFTP staging files | System temporary directory (created per transfer, deleted automatically afterwards) |
| Logs | None by default — diagnostics are printed to stderr when launched from a terminal |

Nabby does **not** read or write `~/.ssh/` (its own config, keys and
known-hosts store are separate, above). Key files you import are
*copied into encrypted keyring storage*; the original file you
imported from is never modified.

## 7. Uninstallation

DEB package:

```bash
sudo apt remove nabby
```

AppImage: simply delete the `Nabby-x86_64.AppImage` file.

Both leave your data directory
(`~/.local/share/com.blackringsecurity.nabby/`) and your keyring
entries in place. **Warning:** deleting that directory or removing
keyring entries will erase your saved hosts and credentials —
only do so if you really want a clean slate. Never delete
`~/.ssh/` in connection with Nabby; Nabby does not use it.

## 8. Troubleshooting

AppImage does not launch:

```bash
./Nabby-x86_64.AppImage --appimage-extract-and-run   # works without FUSE
ldd squashfs-root/usr/share/nabby/nabby | grep "not found"   # after --appimage-extract
```

Missing shared libraries (DEB): reinstall dependencies with
`sudo apt install -f` after installing the package, or check with
`ldd /usr/lib/nabby/nabby | grep "not found"`.

SSH connection problems: confirm host/port/user, then check the
error shown in the terminal tab (authentication vs. network vs.
host-key mismatch are reported distinctly). For a changed server
key, verify the new fingerprint out-of-band before trusting it.

SFTP failures: Nabby needs an SFTP subsystem on the server
(`internal-sftp` on OpenSSH). Upload/download errors are shown per
transfer; cancelled transfers never overwrite the destination file.

Secure storage unavailable: make sure a Secret Service provider
(`gnome-keyring` on GNOME, `kwallet` on KDE) is installed and
unlocked — credentials cannot be saved without one, by design.

## 9. Beta testing plan

Please try, in order, and report results (see below):

- [ ] Install via DEB; launch from the application menu; confirm
      icon and title "Nabby"
- [ ] Resize the window (including below 800×600); confirm the
      sidebar collapses to icons at narrow widths
- [ ] Open Settings; switch theme dark ↔ light; restart; confirm
      the choice persists
- [ ] Open Local Terminal; run `pwd`, `whoami`,
      `echo NABBY_TEST_OK`; resize the window; close the session
- [ ] Generate (or import a throwaway) SSH key; create a test host;
      connect and run a command
- [ ] SFTP: upload a small file, download it back, verify with
      `sha256sum`; cancel a large download mid-transfer
- [ ] Save a dummy password on a throwaway host, restart, reopen —
      then delete the host again
- [ ] Uninstall (DEB: `sudo apt remove nabby`; AppImage: delete the
      file) and confirm your data directory still exists

When reporting a bug, include: distribution + version, CPU
architecture, install method (DEB/AppImage), Nabby version,
exact steps, the exact error text, and relevant logs — **with all
passwords, private keys, tokens, and real host addresses removed**.
Never attach private keys or unredacted connection profiles.

## 10. Compatibility statement

- **Ubuntu 26.04 x86_64: verified** (install/remove, launch,
  themes, window sizes, SSH/SFTP integration tests).
- **RPM (Fedora/openSUSE): not yet natively tested** — the spec is
  prepared but no RPM has been built or installed on those systems.
- **Arch Linux: not yet natively tested** — the PKGBUILD is prepared
  but has not been built with `makepkg` on Arch.
- **Other distributions (incl. Debian, Mint, Manjaro, Pop!_OS):
  compatibility not yet confirmed.** The AppImage and DEB are
  expected to work on recent Debian-family and GTK3-equipped
  desktops, but only Ubuntu 26.04 carries actual test evidence.
- Windows and macOS builds are not available.
