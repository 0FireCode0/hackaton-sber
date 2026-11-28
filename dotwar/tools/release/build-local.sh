#!/usr/bin/env bash
set -u
cd "$(dirname "$0")/../.." || exit 1
endpoint="${DOTWAR_ENDPOINT:-https://parlingmap.ru/dotwar/api}"
export FLUTTER_SWIFT_PACKAGE_MANAGER=true
mkdir -p "$PWD/release"
release_dir="$PWD/release"
failed=0
mkdir -p "$PWD/build/release-staging"

build_macos() {
    flutter build macos --release --no-pub "--dart-define=DOTWAR_ENDPOINT=$endpoint" || return
    local stage
    stage="$(mktemp -d "$PWD/build/release-staging/mac.XXXXXXXX")" || return
    ditto 'build/macos/Build/Products/Release/DotWar.app' "$stage/DotWar.app" || return
    ln -s /Applications "$stage/Applications" || return
    hdiutil create -ov -format UDZO -volname DotWar -srcfolder "$stage" "$release_dir/DotWar-macOS.dmg"
}

build_android() {
    flutter build apk --release --no-pub "--dart-define=DOTWAR_ENDPOINT=$endpoint" || return
    cp 'build/app/outputs/flutter-apk/app-release.apk' "$release_dir/DotWar-Android.apk"
}

build_ios_unsigned() {
    flutter build ios --release --no-codesign --no-pub "--dart-define=DOTWAR_ENDPOINT=$endpoint" || return
    local stage
    stage="$(mktemp -d "$PWD/build/release-staging/ios.XXXXXXXX")" || return
    mkdir -p "$stage/Payload" || return
    ditto 'build/ios/iphoneos/Runner.app' "$stage/Payload/Runner.app" || return
    ditto -c -k --keepParent "$stage/Payload" "$release_dir/DotWar-iOS-unsigned.ipa"
}

for platform in "${@:-all}"; do
    case "$platform" in
        all)
            build_macos || failed=1
            build_android || failed=1
            build_ios_unsigned || failed=1
            ;;
        macos) build_macos || failed=1 ;;
        android) build_android || failed=1 ;;
        ios) build_ios_unsigned || failed=1 ;;
        *) printf 'Unknown platform: %s\n' "$platform"; failed=1 ;;
    esac
done
exit "$failed"
