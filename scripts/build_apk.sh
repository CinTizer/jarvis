#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
FLUTTER_BIN="${FLUTTER_BIN:-$HOME/development/flutter/bin}"
ANDROID_HOME="${ANDROID_HOME:-$HOME/Android/Sdk}"
JAVA_HOME="${JAVA_HOME:-$HOME/development/jdk17}"

export PATH="$FLUTTER_BIN:$ANDROID_HOME/platform-tools:$PATH"
export ANDROID_HOME ANDROID_SDK_ROOT="$ANDROID_HOME" JAVA_HOME

cd "$ROOT/app"
flutter pub get
dart run flutter_launcher_icons
flutter build apk --release

echo
echo "APK: $ROOT/app/build/app/outputs/flutter-apk/app-release.apk"
