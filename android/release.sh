#!/bin/bash
# Build the Android app and publish it as a GitHub release, as an APK that installs
# by hand over the copy already on a phone.
#
#   ./release.sh 0.4.0 "What changed, in a sentence or two."
#   ./release.sh 0.4.0     (notes from "Next build" in TESTING-NOTES.md)
#
# Must run on the Mac that built the installed copies: updates only install if
# they are signed with the same key (currently ~/.android/debug.keystore).
set -euo pipefail
cd "$(dirname "$0")"
VERSION="${1:?usage: ./release.sh <version, e.g. 0.4.0> [\"notes\"]}"
# Without notes of its own, the release says what TESTING-NOTES.md has under "Next build".
NEXT=$(awk '/^## Next build/{on=1; next} /^## /{on=0} on' ../TESTING-NOTES.md | sed '/./,$!d')
NOTES="${2:-${NEXT:-Android build $VERSION}}"
TAG="v$VERSION"

# versionCode must go up with every release, or Android refuses the update.
CODE=$(( $(grep -oE 'versionCode = [0-9]+' app/build.gradle.kts | grep -oE '[0-9]+') + 1 ))
sed -i '' -E "s/versionCode = [0-9]+/versionCode = $CODE/; s/^        versionName = \"[^\"]+\"/        versionName = \"$VERSION\"/" app/build.gradle.kts
# (Only defaultConfig's versionName, the github one: the play flavor keeps its own.)

export JAVA_HOME="${JAVA_HOME:-/opt/homebrew/opt/openjdk@17}"
# The github flavor (com.gyattchores.app, kept from the first name so phones keep updating; debug key) is the APK on the GitHub release. Both flavors'
# tests run, so the Play one can't quietly break.
./gradlew -q testGithubDebugUnitTest testPlayDebugUnitTest assembleGithubRelease
APK="build/DOYOURWORK-$VERSION.apk"
mkdir -p build && cp app/build/outputs/apk/github/release/app-github-release.apk "$APK"

git add app/build.gradle.kts
git commit -q -m "Android $VERSION (versionCode $CODE)"
git push -q origin HEAD
gh release create "$TAG" "$APK" --title "DOYOURWORK Android $VERSION" --notes "$NOTES" --target "$(git rev-parse HEAD)"
echo "Released $TAG (versionCode $CODE)"
