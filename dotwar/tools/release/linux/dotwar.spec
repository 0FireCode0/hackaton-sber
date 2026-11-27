# Bundled Flutter libraries are implementation details, not system providers.
%global __provides_exclude_from ^/opt/dotwar/.*$
%global __requires_exclude ^(libflutter_linux_gtk|libfile_selector_linux_plugin)\.so.*$
# Keep Flutter's already-built engine and AOT snapshot intact.
%global __os_install_post %{nil}
%global debug_package %{nil}

Name: dotwar
Version: %{dotwar_version}
Release: %{dotwar_release}
Summary: DotWar territory capture game
License: LicenseRef-NotSpecified
URL: https://github.com/0FireCode0/hackaton-sber
Requires: gtk3
Requires: libglvnd-egl
Requires: libglvnd-glx

%description
Play locally against other players or a bot, on a LAN or online.

%install
mkdir -p '%{buildroot}'
cp -a '%{dotwar_root}/.' '%{buildroot}/'

%files
/opt/dotwar
%{_bindir}/dotwar
%{_datadir}/applications/ru.dotwar.dotwar.desktop
%{_datadir}/metainfo/ru.dotwar.dotwar.metainfo.xml
%{_datadir}/icons/hicolor/256x256/apps/ru.dotwar.dotwar.png
