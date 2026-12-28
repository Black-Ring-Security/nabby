# Nabby Linux — distribution test plan

Repeatable manual + container checks for the Linux testing release.
Only Ubuntu 26.04 is verified today; every other distribution below
is a plan to execute, not a support claim. Record results per
distribution in a table like the one at the bottom of this file.

## 0. What you need

- The release artifacts: `nabby_1.1.7+9_amd64.deb` and
  `Nabby-x86_64.AppImage` (verify with `sha256sum -c SHA256SUMS`).
- For SSH/SFTP checks: a throwaway loopback server (below) — never
  production hosts, never your real keys.

## 1. Native package install / remove (per distribution family)

Debian family (Ubuntu, Debian, Mint, Pop!_OS):

```bash
sudo apt install ./nabby_1.1.7+9_amd64.deb
ls -l /usr/bin/nabby /usr/lib/nabby/nabby /usr/share/applications/nabby.desktop
dpkg -l nabby
sha256sum ~/.local/share/com.blackringsecurity.nabby/shared_preferences.json > /tmp/before.sha   # if the file exists
sudo apt remove nabby
sha256sum -c /tmp/before.sha   # user data must be unchanged
```

Fedora / openSUSE (after building the RPM on that system, see BUILD.md):

```bash
sudo dnf install ./nabby-1.1.7-9.*.x86_64.rpm       # Fedora
sudo zypper install ./nabby-1.1.7-9.*.x86_64.rpm    # openSUSE
rpm -ql nabby
sudo dnf remove nabby        # or: sudo zypper remove nabby
```

Arch / Manjaro (after `makepkg` in `packaging/arch/`):

```bash
sudo pacman -U nabby-1.1.7-9-x86_64.pkg.tar.zst
pacman -Ql nabby
sudo pacman -R nabby
```

Expected: menu entry "Nabby" appears/disappears with install/remove;
the data directory above survives removal byte-identical.

## 2. Startup and desktop integration (real desktop session required)

1. Launch from the applications menu (not a terminal). Window title
   must be **Nabby**, icon must render (not a generic placeholder).
2. Default window is 1280×720; try to shrink below 800×600 — the
   window must refuse to go smaller. Resize to 800×600 (sidebar
   becomes the icon rail), 1024×768, 1920×1080: no clipped controls,
   no horizontal overflow, no overlapping text.
3. Toggle light/dark in Settings → Appearance; restart the app and
   confirm the choice persists.
4. Collapse/expand the sidebar with its chevron button; open SSH Keys
   and Settings from the sidebar; confirm the mobile-only entries
   (Linux env, battery, background service, share) are absent.

These need a real desktop session (Wayland/X11 with a window manager);
they cannot be meaningfully automated in a headless container.

## 3. Local terminal (real desktop session)

1. Open **Local Terminal** (home tile or sidebar icon).
2. Run `pwd` (expect your home directory), `whoami`, and
   `echo NABBY_TEST_OK` (expect the marker back).
3. Resize the window mid-session; run `stty size` and confirm the
   reported rows/columns track the new size.
4. Close the session from the sidebar ✕; confirm the tab disappears
   and the app returns to the Hosts screen.
5. In Settings, confirm the extra-keys bar is off by default on a
   fresh profile, and that toggling it on takes effect immediately.

## 4. SSH / SFTP (loopback test server only)

Automated core check (any Linux host with the repo + `openssh-server`):

```bash
tool/test_ssh.sh   # disposable sshd on 127.0.0.1:2222, temp keys, self-cleaning
```

Expected: all integration tests pass (note: under a remote shell
that loads ble.sh, the pre-typed-after-Ctrl+C step can be consumed
by the remote shell — environment artifact, see LINUX_COMPATIBILITY.md).

Manual UI check (real desktop session):

1. Start the same loopback server via `tool/test_ssh.sh` logic or
   your own throwaway `sshd -D -f <config>` on 127.0.0.1:2222 with a
   temporary key you generated for the test (never a real key).
2. In Nabby: import that temporary private key (SSH Keys → import),
   create a host `127.0.0.1:2222` with your test username, connect.
3. In the terminal run `echo ok` and `exit` paths; try a wrong
   password / unreachable port and confirm a clean error, no hang.
4. Open SFTP for the host: browse to a scratch directory you created
   for the test, upload a small file, download it back, and check
   `sha256sum` matches both sides; confirm there is **no Share
   action** in file actions on Linux; cancel a large download
   mid-transfer and confirm no partial file lands in `~/Downloads`.
5. Tear down the test directory and server; delete the test profile.

## 5. Secure credential storage (real desktop session)

1. With an unlocked desktop keyring (GNOME Keyring or KWallet):
   create a host with a **dummy** password (e.g. `PHASETEST-DUMMY-1`)
   and the "save password" path the form offers; save.
2. Quit and relaunch Nabby; reopen the host — the saved credential
   must be retrievable by the app (connect attempt uses it; wrong
   dummy values must fail auth against the loopback server, proving
   retrieval rather than plaintext reuse).
3. Confirm no plaintext: searching the app data directory for the
   dummy marker must find nothing:
   `grep -r PHASETEST-DUMMY-1 ~/.local/share/com.blackringsecurity.nabby/`
   (expected: no matches).
4. Delete the host profile; relaunch; confirm it stays deleted.
5. Locked/absent keyring: in a throwaway container/VM session
   without a Secret Service, saving must fail with a clean error —
   never a plaintext fallback. Do not lock your real keyring to
   test this; use the container recipe in section 6.

## 6. Containers vs. real desktop — what runs where

Containers (headless CI-style jobs) **can** cover:

- Package builds: `packaging/build-deb.sh` (Debian/Ubuntu image),
  `packaging/rpm/build-rpm.sh` (Fedora/openSUSE image with
  `rpm-build` installed there), `makepkg` (Arch image, run as a
  non-root builder user), and AppImage staging + `appimagetool`
  extraction.
- Package inspection: `dpkg-deb --info/--contents`,
  `rpm -qpi/-qpl`, `pacman -Ql` equivalents, `desktop-file-validate`.
- App startup smoke under Xvfb:
  `xvfb-run -a timeout 15 nabby` (expect the Impeller log line and a
  clean timeout kill, no crash) — layout/appearance NOT covered.
- SSH/SFTP service tests: `tool/test_ssh.sh` inside the container.
- Secret Service round-trip: `dbus-run-session` + a throwaway
  `gnome-keyring-daemon` with a test-only keyring password inside
  the container (never your real keyring), then run section 5's
  libsecret-level checks there.

Containers **cannot** cover (needs a real desktop session):

- Application-menu appearance, icon rendering in the shell, window
  titlebar integration, theme following the system.
- Real Wayland/X11 window resizing against a real window manager,
  fractional scaling, dialog positioning.
- Native file-chooser portals doing real selections, keyring unlock
  prompts, and any pointer/keyboard interaction through the actual
  window (GNOME/Wayland drops synthetic X11 input; use a human
  tester following sections 2–5).

Example container smoke (Fedora):

```bash
podman run --rm -it fedora:42 bash
dnf install -y rpm-build xorg-x11-server-Xvfb dbus-daemon
# copy the repo + a prebuilt bundle (or flutter SDK) in, then:
packaging/rpm/build-rpm.sh
rpm -qpi dist/rpm/nabby-*.rpm
xvfb-run -a timeout 15 /usr/lib/nabby/nabby || true
```

## 7. CI extension proposal (not implemented by this document)

Add a **separate** workflow file (e.g. `.github/workflows/linux.yml`)
so the existing Android jobs in `ci.yml`/`release.yml` are untouched:

- `linux-build` job on `ubuntu-24.04`: install the BUILD.md
  prerequisites, `flutter build linux --release`,
  `packaging/build-deb.sh`, stage the AppDir, upload artifacts.
- Container matrix jobs (`fedora:42`, `opensuse/tumbleweed`,
  `archlinux`, `debian:13`): build the respective package and run
  the Xvfb smoke + `tool/test_ssh.sh`.
- No new secrets; no changes to existing triggers or signing steps.

## 8. Result recording

| Distribution | Install | Menu/Icon | Terminal | SSH | SFTP | Secrets | Removal | Date/Tester |
|---|---|---|---|---|---|---|---|---|
| Ubuntu 26.04 | ✅ verified | ✅ verified | ✅ verified | ✅ verified | ✅ verified | ◐ OS-level | ✅ verified | 2026-12, project CI/dev |
| Debian 13 | ☐ | ☐ | ☐ | ☐ | ☐ | ☐ | ☐ | |
| Linux Mint | ☐ | ☐ | ☐ | ☐ | ☐ | ☐ | ☐ | |
| Fedora | ☐ | ☐ | ☐ | ☐ | ☐ | ☐ | ☐ | |
| openSUSE | ☐ | ☐ | ☐ | ☐ | ☐ | ☐ | ☐ | |
| Arch Linux | ☐ | ☐ | ☐ | ☐ | ☐ | ☐ | ☐ | |
| Manjaro | ☐ | ☐ | ☐ | ☐ | ☐ | ☐ | ☐ | |

Fill one row per tested system; only then upgrade that
distribution's classification in `LINUX_COMPATIBILITY.md` from
THEORETICAL to VERIFIED.
