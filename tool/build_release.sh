#!/usr/bin/env bash
# Builds all Android release files into dist/.
# Usage: tool/build_release.sh <version> <build-number> <signed: true|false>
set -euo pipefail
cd "$(dirname "$0")/.."

version="$1"
build="$2"
signed="$3"
name="vorratswacht-$version"
[[ "$signed" == true ]] || name="$name-test"
args=(--release "--build-name=$version" "--build-number=$build")
out=build/app/outputs

rm -rf dist
mkdir dist

flutter build apk "${args[@]}"
cp "$out/flutter-apk/app-release.apk" "dist/$name-universal.apk"

flutter build apk --split-per-abi "${args[@]}"
for abi in arm64-v8a armeabi-v7a x86_64; do
  cp "$out/flutter-apk/app-$abi-release.apk" "dist/$name-$abi.apk"
done

# The Play Store only accepts bundles signed with the real upload key.
if [[ "$signed" == true ]]; then
  flutter build appbundle "${args[@]}"
  cp "$out/bundle/release/app-release.aab" "dist/$name.aab"
fi

cd dist
sha256sum -- * > SHA256SUMS.txt
cat SHA256SUMS.txt
