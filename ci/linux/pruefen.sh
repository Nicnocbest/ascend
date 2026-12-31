#!/bin/bash
# Prüft die ganze App ohne Mac auf Tippfehler und falsche Typen. SwiftUI, HealthKit und der Rest sind durch die Dateien in Attrappen ersetzt.
# Fehlt dort etwas, trag es mit der echten Signatur ein. Ob es schön aussieht und wirklich läuft, zeigt erst der Bau auf dem Mac.
cd "$(dirname "$(readlink -f "$0")")"; export PATH=/opt/swift/usr/bin:$PATH; W=../../Ascend; T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
for m in CoreGraphics CoreVideo ImageIO Vision AVFoundation UIKit UniformTypeIdentifiers LocalAuthentication AudioToolbox UserNotifications SwiftUI Combine Charts Photos PhotosUI AppIntents HealthKit SceneKit CoreMotion BackgroundTasks ActivityKit AlarmKit simd ARKit; do
  swiftc -swift-version 5 -emit-module -parse-as-library -module-name $m -I "$T" -o "$T/$m.swiftmodule" Attrappen/$m.swift 2>&1 | grep error
done
sed 's/@Entry var onGlass: Bool = false/var onGlass: Bool { get { false } set {} }/' $W/UI/Theme.swift > "$T/Theme.swift"
grep -v "^#Preview" $W/UI/FigureView.swift > "$T/FigureView.swift"
UI=$(ls $W/UI/*.swift | grep -vE "/(Theme|FigureView)\.swift"); SV=$(ls $W/Services/*.swift | grep -vE "/(Img|Demo)\.swift")
OUT=$(swiftc -swift-version 5 -typecheck -parse-as-library -continue-building-after-errors -I "$T" Attrappen/Helpers.swift "$T/Theme.swift" "$T/FigureView.swift" $W/Core/*.swift $SV $UI $W/AscendApp.swift 2>&1 | grep -E "error:|warning:" | grep -v addObserver | sort -u)
OUT+=$(swiftc -parse $W/Services/Demo.swift $W/Services/Img.swift ../../AscendUITests/*.swift 2>&1 | grep error:)
[ -z "$OUT" ] && echo "Alles in Ordnung" || { echo "$OUT" | cut -c1-240 | head -40; exit 1; }
