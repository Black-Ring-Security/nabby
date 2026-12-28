# Nabby — unofficial RPM for Fedora and openSUSE (Leap / Tumbleweed).
#
# This is a binary-repackaging spec: it installs the prebuilt Flutter
# Linux bundle (see packaging/rpm/build-rpm.sh, which produces the
# source tarball). It is not a from-source Fedora package review build.
#
# Version mapping: pubspec.yaml carries 1.1.7+9; the '+' build suffix
# is expressed as the RPM Release number (9) because the upstream
# version (1.1.7) is the part the raw tarball name tracks.

Name:           nabby
Version:        1.1.7
Release:        9%{?dist}
Summary:        SSH terminal and SFTP client for Linux
License:        MIT
URL:            https://black-ring-security.github.io/nabby/

Source0:        nabby-%{version}.tar.gz

ExclusiveArch:  x86_64
BuildArch:      x86_64

# Prebuilt bundle carries no debug info; skip debuginfo generation.
%global debug_package %{nil}

# Runtime dependencies, by distribution family. The Flutter bundle
# links these system libraries directly (libgtk-3, libglib/gio/gobject,
# libepoxy via libflutter_linux_gtk, libsecret via the secure-storage
# plugin); rpmbuild additionally auto-generates soname-level Requires
# from the bundled ELF objects, which is harmless duplication.
%if 0%{?fedora}
Requires:       gtk3
Requires:       glib2
Requires:       libepoxy
Requires:       libsecret
%elif 0%{?suse_version}
Requires:       libgtk-3-0
Requires:       libglib-2_0-0
Requires:       libepoxy0
Requires:       libsecret-1-0
%else
Requires:       libgtk-3.so.0()(64bit)
Requires:       libglib-2.0.so.0()(64bit)
Requires:       libepoxy.so.0()(64bit)
Requires:       libsecret-1.so.0()(64bit)
%endif

%description
Nabby is a free, open source SSH terminal and SFTP file manager for
Linux, modelled after Tabby. It supports password,
keyboard-interactive and public-key authentication, host-key
verification, SFTP browsing and transfers, port forwarding, and
local terminal sessions.

%prep
%autosetup -n nabby-%{version}

%build
# No compilation: the source tarball carries the prebuilt Flutter
# Linux bundle (binary + lib/ + data/) staged by build-rpm.sh.

%install
install -Dpm0755 nabby %{buildroot}%{_libdir}/nabby/nabby
cp -a lib data %{buildroot}%{_libdir}/nabby/
# Plugin libraries built by Flutter carry a build-machine RUNPATH
# (the ephemeral .plugin_symlinks dir) that Fedora's rpath check
# rejects. Runtime resolution uses the binary's $ORIGIN/lib RUNPATH,
# so drop the stale entries when patchelf is available.
if command -v patchelf >/dev/null 2>&1; then
  for lib in %{buildroot}%{_libdir}/nabby/lib/*.so; do
    patchelf --remove-rpath "$lib"
  done
fi
install -Dpm0644 nabby.desktop %{buildroot}%{_datadir}/applications/nabby.desktop
for size in 128 256 512; do
  install -Dpm0644 icons/hicolor/${size}x${size}/apps/nabby.png \
    %{buildroot}%{_datadir}/icons/hicolor/${size}x${size}/apps/nabby.png
done
install -d %{buildroot}%{_bindir}
ln -s %{_libdir}/nabby/nabby %{buildroot}%{_bindir}/nabby

%files
%license LICENSE
%{_bindir}/nabby
%{_libdir}/nabby/
%{_datadir}/applications/nabby.desktop
%{_datadir}/icons/hicolor/128x128/apps/nabby.png
%{_datadir}/icons/hicolor/256x256/apps/nabby.png
%{_datadir}/icons/hicolor/512x512/apps/nabby.png

%changelog
* Sat Dec 26 2026 Black Ring Security - 1.1.7-9
- Initial unofficial RPM (Fedora / openSUSE) for the Linux testing release.
