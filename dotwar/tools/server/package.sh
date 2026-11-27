#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/../../.."
mkdir -p dotwar/release
# Includes only source/configuration needed by the Linux server, no app data.
tar -czf dotwar/release/DotWar-server-source.tar.gz main.cpp \
    dotwar/core/pubspec.yaml dotwar/core/pubspec.lock dotwar/core/bin/server.dart dotwar/core/lib \
    dotwar/native/pubspec.yaml dotwar/native/hook dotwar/native/lib dotwar/native/src \
    dotwar/tools/server/dotwar.service dotwar/tools/server/dotwar-location.conf
