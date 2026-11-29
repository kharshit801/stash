#!/bin/bash
# Builds a universal, signed Stash.app and packages it as dist/Stash.dmg.
#   scripts/release.sh 1.2.0
set -euo pipefail
cd "$(dirname "$0")/.."

VERSION="${1:?usage: scripts/release.sh <version>}"
UNIVERSAL=1 VERSION="$VERSION" ./build.sh

STAGE="$(mktemp -d)"
cp -R build/Stash.app "$STAGE/"
ln -s /Applications "$STAGE/Applications"

mkdir -p dist
rm -f dist/Stash.dmg
hdiutil create -quiet -volname "Stash $VERSION" -srcfolder "$STAGE" -fs HFS+ -format UDZO -ov dist/Stash.dmg
rm -rf "$STAGE"
echo "Packaged dist/Stash.dmg ($(du -h dist/Stash.dmg | cut -f1))"
