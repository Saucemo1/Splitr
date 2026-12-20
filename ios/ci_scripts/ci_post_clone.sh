#!/bin/sh
# Xcode Cloud runs this after cloning the repository, before it builds
# ios/Runner.xcworkspace. It installs the Flutter version CI uses, fetches
# packages, writes Flutter's build settings and installs the CocoaPods.
set -e

FLUTTER_VERSION="3.50.3" # Keep in step with .github/workflows/ci.yml.

# The build number Apple sees: Xcode Cloud's own counter plus 100, so every
# Xcode Cloud build is unique and newer than the builds uploaded by hand
# (1.1.0 was build 2). The version name still comes from pubspec.yaml.
BUILD_NUMBER=$((${CI_BUILD_NUMBER:-0} + 100))

git clone https://github.com/flutter/flutter.git --depth 1 \
  --branch "$FLUTTER_VERSION" "$HOME/flutter"
export PATH="$HOME/flutter/bin:$PATH"

cd "$CI_PRIMARY_REPOSITORY_PATH"
flutter --version
flutter precache --ios
flutter pub get
flutter build ios --config-only --release --no-codesign \
  --build-number="$BUILD_NUMBER"

HOMEBREW_NO_AUTO_UPDATE=1 brew install cocoapods
cd ios
LANG=en_US.UTF-8 LC_ALL=en_US.UTF-8 pod install

exit 0
