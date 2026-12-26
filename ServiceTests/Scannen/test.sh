#!/bin/bash
# Spielt das Scannen ohne Mac durch: Hose, Strichcode, Anruf, kein Bild, schnell auf und zu. Kamera, Vision und Bewegung sind nachgebaut, der Ablauf ist der echte aus Ascend/Services/ScanCamera.swift.
# WETTLAUF=1 sucht zusätzlich nach Zugriffen von zwei Threads zugleich.
set -u
cd "$(dirname "$(readlink -f "$0")")"; export PATH=/opt/swift/usr/bin:$PATH; W=../../Ascend; T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
FLAG=(-swift-version 5 -Onone); [ -n "${WETTLAUF:-}" ] && FLAG+=(-sanitize=thread)
for m in AVFoundation Vision CoreMotion; do
  swiftc "${FLAG[@]}" -suppress-warnings -emit-module -emit-library -static -parse-as-library -module-name $m -I "$T" -emit-module-path "$T/$m.swiftmodule" -o "$T/lib$m.a" $m.swift || exit 1
done
# Vom Kern nur, was dazugehört
{ echo 'import Foundation'; sed -n '/^struct Vec:/,/^}/p' $W/Core/Posture.swift; sed -n '/^struct Pt:/,/^}/p' $W/Core/Pixels.swift; echo 'enum Head {'; sed -n '/static func curve(_ v/,/^    }/p' $W/Core/Hair.swift; echo '}'; } > "$T/Teil.swift"
swiftc "${FLAG[@]}" -suppress-warnings -I "$T" -L "$T" -lVision -lCoreMotion -lAVFoundation -o "$T/scannen" main.swift "$T/Teil.swift" $W/Core/{Pants,ScanFlow,ScanDrawing}.swift $W/Services/ScanCamera.swift || exit 1
# Einmal ohne das Gelernte, einmal mit: Hose.bin zeigt genau dahin, wo die nachgebaute Vision Hosen hinlegt
OHNE=1 "$T/scannen" || exit 1
python3 -c "import struct,sys; sys.stdout.buffer.write(struct.pack('<769f', *[1.0 if i == 5 else 0.0 for i in range(768)], 0.0))" > "$T/Hose.bin"
"$T/scannen"
