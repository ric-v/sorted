#!/bin/bash
# Builds and signs the app without Gradle.
# Needs (Ubuntu): apt install openjdk-21-jdk-headless aapt apksigner zipalign dalvik-exchange android-sdk-platform-23
# Usage: build.sh <keystore> <password file> <output.apk>
#
# local.properties (not in git) can hold a line "package=com.example.sorted" to build under your own app id.
# Android only updates an installed app when its id and signing key stay the same, so keep both.
set -euo pipefail
KS=$(realpath "$1"); PW=$(realpath "$2"); OUT=$(realpath -m "$3")
cd "$(dirname "$0")"
SDK=${ANDROID_JAR:-/usr/lib/android-sdk/platforms/android-23/android.jar}; T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
PKG=$(sed -n 's/^package=//p' local.properties 2>/dev/null || true); PKG=${PKG:-app.sorted}
[[ $PKG =~ ^[a-z][a-z0-9_]*(\.[a-z][a-z0-9_]*)+$ ]] || { echo "Not a valid package name: $PKG" >&2; exit 1; }
cp -r src AndroidManifest.xml "$T"
if [ "$PKG" != app.sorted ]; then find "$T/src" "$T/AndroidManifest.xml" -type f -exec sed -i "s/app\.sorted\b/$PKG/g" {} +; fi
mkdir -p "$T/gen" "$T/cls"
aapt package -f -m -J "$T/gen" -M "$T/AndroidManifest.xml" -S res -A assets -I "$SDK" -F "$T/a.apk"
javac -nowarn -encoding UTF-8 -source 8 -target 8 -bootclasspath "$SDK" -d "$T/cls" $(find "$T/src" "$T/gen" -name '*.java')
dalvik-exchange --dex --min-sdk-version=26 --output="$T/classes.dex" "$T/cls"
(cd "$T" && aapt add a.apk classes.dex >/dev/null)
zipalign -f 4 "$T/a.apk" "$T/b.apk"
apksigner sign --ks "$KS" --ks-pass "file:$PW" --out "$OUT" "$T/b.apk"
apksigner verify "$OUT" && echo "Built $OUT as $PKG"
