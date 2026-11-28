#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/../.."

if [[ $(uname -m) != x86_64 ]]; then
    echo 'Linux packaging requires an x86_64 host and Flutter bundle.' >&2
    exit 1
fi

release=$(awk '$1 == "version:" { print $2; exit }' pubspec.yaml)
version=${release%%+*}
revision=${release#*+}
app_id=ru.dotwar.dotwar
packaging="$PWD/tools/release/linux"
output="$PWD/release"
mkdir -p "$output" build/release-staging
stage=$(mktemp -d "$PWD/build/release-staging/linux.XXXXXXXX")
trap 'rm -rf "$stage"' EXIT

if [[ -n ${DOTWAR_LINUX_BUNDLE:-} ]]; then
    bundle=$(realpath "$DOTWAR_LINUX_BUNDLE")
else
    endpoint=${DOTWAR_ENDPOINT:-https://parlingmap.ru/dotwar/api}
    flutter build linux --release "--dart-define=DOTWAR_ENDPOINT=$endpoint"
    bundle="$PWD/build/linux/x64/release/bundle"
fi
test -x "$bundle/dotwar" -a -f "$bundle/lib/libapp.so"

root="$stage/root"
install -d "$root/opt/dotwar"
cp -a "$bundle/." "$root/opt/dotwar/"
install -Dm755 "$packaging/launch" "$root/usr/bin/dotwar"
install -Dm644 "$packaging/$app_id.desktop" "$root/usr/share/applications/$app_id.desktop"
install -Dm644 "$packaging/$app_id.appdata.xml" "$root/usr/share/metainfo/$app_id.metainfo.xml"
install -Dm644 macos/Runner/Assets.xcassets/AppIcon.appiconset/app_icon_256.png \
    "$root/usr/share/icons/hicolor/256x256/apps/$app_id.png"

desktop-file-validate "$root/usr/share/applications/$app_id.desktop"
appstreamcli validate --no-net "$root/usr/share/metainfo/$app_id.metainfo.xml"

# AppImage uses the same desktop metadata and private Flutter bundle.
appdir="$stage/AppDir"
cp -a "$root" "$appdir"
mv "$appdir/usr/share/metainfo/$app_id.metainfo.xml" \
    "$appdir/usr/share/metainfo/$app_id.appdata.xml"
install -m755 "$packaging/AppRun" "$appdir/AppRun"
ln -s "usr/share/applications/$app_id.desktop" "$appdir/$app_id.desktop"
ln -s "usr/share/icons/hicolor/256x256/apps/$app_id.png" "$appdir/$app_id.png"
ln -s "$app_id.png" "$appdir/.DirIcon"
appimage="DotWar-$version-x86_64.AppImage"
ARCH=x86_64 VERSION="$version" APPIMAGE_EXTRACT_AND_RUN=1 "${APPIMAGETOOL:-appimagetool}" \
    --no-appstream "$appdir" "$stage/$appimage"
mv -f "$stage/$appimage" "$output/$appimage"
install -m644 "$packaging/$app_id.appdata.xml" "$output/$app_id.appdata.xml"

# A DEB consists of a version marker, control archive and filesystem archive.
installed_size=$(du -sk "$root" | cut -f1)
mkdir "$stage/debian"
cat > "$stage/debian/control" <<EOF
Package: dotwar
Version: $version-$revision
Section: games
Priority: optional
Architecture: amd64
Maintainer: DotWar project
Installed-Size: $installed_size
Depends: libc6 (>= 2.39), libstdc++6, libgtk-3-0t64 | libgtk-3-0, libegl1, libgl1
Description: DotWar territory capture game
 Play locally against other players or a bot, on a LAN or online.
EOF
printf '2.0\n' > "$stage/debian-binary"
tar --owner=0 --group=0 --numeric-owner -cJf "$stage/control.tar.xz" -C "$stage/debian" .
tar --owner=0 --group=0 --numeric-owner -cJf "$stage/data.tar.xz" -C "$root" .
ar rc "$stage/dotwar.deb" "$stage/debian-binary" "$stage/control.tar.xz" "$stage/data.tar.xz"
install -m644 "$stage/dotwar.deb" "$output/dotwar_${version}-${revision}_amd64.deb"

rpmbuild -bb --nodeps --define "_topdir $stage/rpm" --define "_rpmdir $stage/rpm-out" \
    --define "dotwar_root $root" --define "dotwar_version $version" \
    --define "dotwar_release $revision" "$packaging/dotwar.spec"
install -m644 "$stage/rpm-out/x86_64/dotwar-$version-$revision.x86_64.rpm" "$output/"

mkdir "$stage/arch"
cp "$packaging/PKGBUILD" "$stage/arch/"
(
    cd "$stage/arch"
    DOTWAR_PKGROOT="$root" DOTWAR_VERSION="$version" DOTWAR_RELEASE="$revision" \
        PKGDEST="$stage/arch" PKGEXT=.pkg.tar.zst \
        makepkg --nodeps
)
install -m644 "$stage/arch/dotwar-$version-$revision-x86_64.pkg.tar.zst" "$output/"
