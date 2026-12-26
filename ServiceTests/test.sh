#!/bin/bash
# Spielt die Messung mit den AirPods ohne Mac durch: Einmessen, Warnung, Training, Hintergrund, Pause, Mitternacht, Neustart.
# Braucht swiftc und gcc unter Linux. iOS wird durch die Dateien in Attrappen ersetzt, der Ablauf ist der echte aus Ascend/Services.
set -u
cd "$(dirname "$(readlink -f "$0")")"; export PATH=/opt/swift/usr/bin:$PATH; W=../Ascend; T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
gcc -O2 -shared -fPIC -o "$T/libzeit.so" zeit.c -ldl || exit 1
for m in UIKit UserNotifications AVFoundation AudioToolbox CoreMotion; do
  swiftc -swift-version 5 -O -emit-module -emit-library -static -parse-as-library -module-name $m -I "$T" -emit-module-path "$T/$m.swiftmodule" -o "$T/lib$m.a" Attrappen/$m.swift || exit 1
done
# Aus zwei großen Dateien nur der Teil ohne Kamera und Oberfläche
{ printf 'import Foundation\nimport Observation\nimport UIKit\nimport UserNotifications\n'; sed -n '/^\/\/\/ Seite, die gleich aufgehen soll/,/^\/\/\/ Eine einzige Datei mit allem/p' $W/Services/System.swift | sed '$d'; } > "$T/Teil.swift"
{ echo 'import Foundation'; sed -n '/^enum Beep {/,/^}/p' $W/Services/Camera.swift; } > "$T/Beep.swift"
swiftc -swift-version 5 -Onone -suppress-warnings -I "$T" -L "$T" -lUIKit -lUserNotifications -lAVFoundation -lAudioToolbox -lCoreMotion -o "$T/test" main.swift Ersatz.swift "$T/Teil.swift" "$T/Beep.swift" $W/Core/*.swift $W/Services/{AppStore,PostureService,PostureLog,HeadSensor,EarTone,CoachService,NodService}.swift || exit 1
# Der Wecker, mit einem nachgebauten iOS, das wirklich klingelt
for m in AppIntents ActivityKit SwiftUI AlarmKit; do
  swiftc -swift-version 5 -O -suppress-warnings -emit-module -emit-library -static -parse-as-library -module-name $m -I "$T" -emit-module-path "$T/$m.swiftmodule" -o "$T/lib$m.a" Wecker/$m.swift || exit 1
done
swiftc -swift-version 5 -Onone -suppress-warnings -I "$T" -L "$T" -lAlarmKit -lSwiftUI -lActivityKit -lAppIntents -lUIKit -lUserNotifications -lAVFoundation -lAudioToolbox -lCoreMotion -o "$T/wecker" Wecker/main.swift Wecker/lampen.swift Wecker/Farbe.swift Ersatz.swift "$T/Teil.swift" "$T/Beep.swift" $W/Core/*.swift $W/Services/{AppStore,AlarmService,LampService,LampLink,EarTone,PostureLog,HeadSensor}.swift || exit 1
# Die Handyzeit, ohne ihr Fenster
swiftc -swift-version 5 -O -suppress-warnings -emit-module -emit-library -static -parse-as-library -module-name LocalAuthentication -emit-module-path "$T/LocalAuthentication.swiftmodule" -o "$T/libLocalAuthentication.a" Handy/LocalAuthentication.swift || exit 1
sed '/^\/\/ MARK: Fenster/,$d' $W/Services/PhoneGate.swift > "$T/Gate.swift"
swiftc -swift-version 5 -Onone -suppress-warnings -I "$T" -L "$T" -lAlarmKit -lSwiftUI -lActivityKit -lAppIntents -lLocalAuthentication -lUIKit -lUserNotifications -lAVFoundation -lAudioToolbox -lCoreMotion -o "$T/handy" Handy/main.swift Wecker/Farbe.swift Ersatz.swift "$T/Teil.swift" "$T/Beep.swift" "$T/Gate.swift" $W/Core/*.swift $W/Services/{AppStore,AlarmService,LampService,LampLink,EarTone,PostureLog,HeadSensor}.swift || exit 1
mkdir "$T/home" "$T/nacht" "$T/tag"; export HOME="$T/home" LD_PRELOAD="$T/libzeit.so"
"$T/test" && TEIL=2 "$T/test" || exit 1
HOME="$T/nacht" TZ=Europe/Berlin "$T/wecker" || exit 1
HOME="$T/tag" TZ=Europe/Berlin "$T/handy"
