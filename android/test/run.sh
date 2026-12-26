#!/bin/bash
# Tests the Android capture (parser, merge and saving) without a phone, on made-up data.
# Needs a JDK and the package libandroid-json-java. Usage: android/test/run.sh [finance.json]   (some checks expect the made-up file)
set -euo pipefail
cd "$(dirname "$0")/../.."
J=${JSON_JAR:-/usr/share/java/com.android.json-android-10.0.0.jar}; B=/tmp/tc; S=android/app/src/main/java/app/sorted
rm -rf "$B"; mkdir "$B"
if [ $# -gt 0 ]; then F=$(realpath "$1"); else F=$B/sample.json; python3 tools/make_sample.py "$F"; fi
javac -nowarn -encoding UTF-8 -cp "$J" -d "$B" "$S"/{Parser,Ledger,Portable,App,Rows,Bills,Intake,Similar}.java android/test/T.java $(find android/test/fake -name '*.java')
java -cp "$B:$J" T "$F"
java -cp "$B:$J" app.sorted.SyncTest "$F" "$B/synced.json"
