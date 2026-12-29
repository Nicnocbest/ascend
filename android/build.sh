#!/bin/bash
# Baut die App ohne Gradle: braucht nur ANDROID_HOME und Java. Ergebnis: out/Ascend-unsigniert.apk
set -euo pipefail
cd "$(dirname "$0")"
BT=$(ls -d "$ANDROID_HOME"/build-tools/3[4-9]* | sort -V | tail -1); JAR=$(ls -d "$ANDROID_HOME"/platforms/android-3[4-9]/android.jar | sort -V | tail -1)
rm -rf out && mkdir -p out/gen out/classes
"$BT/aapt2" compile --dir res -o out/res.zip
"$BT/aapt2" link -o out/a.apk -I "$JAR" --manifest AndroidManifest.xml -A assets --java out/gen ${DEBUG:+--debug-mode} out/res.zip
javac --release 11 -encoding UTF-8 -Xlint:-options -cp "$JAR" -d out/classes $(find src out/gen -name '*.java')
"$BT/d8" --release --min-api 26 --lib "$JAR" --output out $(find out/classes -name '*.class')
(cd out && zip -q a.apk classes.dex)
"$BT/zipalign" -f -p 4 out/a.apk out/Ascend-unsigniert.apk
cp "$BT/lib/apksigner.jar" out/
"$BT/aapt2" dump badging out/Ascend-unsigniert.apk | head -4
