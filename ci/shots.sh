#!/bin/bash
# Startet die App im Simulator mit Beispieldaten und fotografiert die Screens.
set -u
APP="$1"; OUT="$2"; ID=de.nicnocc.ascend
mkdir -p "$OUT"
# Das iPhone 16e ist so schmal wie das iPhone 15. Nur wenn es fehlt, nehmen wir das etwas breitere iPhone 17.
DEV=$(xcrun simctl list devices available -j | python3 -c "import json,sys;d=json.load(sys.stdin)['devices'];print([x['udid'] for n in ('iPhone 16e','iPhone 17') for k,v in sorted(d.items(),reverse=True) if 'iOS' in k for x in v if x['name']==n][0])")
xcrun simctl boot "$DEV"; xcrun simctl bootstatus "$DEV" -b >/dev/null
xcrun simctl ui "$DEV" appearance dark
xcrun simctl status_bar "$DEV" override --time 7:02 --batteryState charged --batteryLevel 100 --cellularBars 4 --wifiBars 3
# „[probe]“ legt ein Testbild dorthin, wo beim Verpacken die echten Produktbilder landen. So zeigt sich, ob die App sie findet.
if [[ "${MSG:-}" == *"[probe]"* ]]; then
  mkdir -p "$APP/Produkte"; cp "$(find "$APP" -maxdepth 1 -name 'AppIcon*.png' | head -1)" "$APP/Produkte/acid.png" && codesign -f -s - "$APP"; ls -la "$APP/Produkte"
fi
xcrun simctl install "$DEV" "$APP"
# Die älteren Macs brauchen für alles länger
SLOW=1; [ "$(uname -m)" = x86_64 ] && SLOW=3
shot() { # Name, Wartezeit, Argumente
  local name="$1" wait="$2"; shift 2
  xcrun simctl launch --terminate-running-process "$DEV" $ID -demo -today 2026-12-23 -AppleLanguages "(de)" -AppleLocale de_DE "$@" >/dev/null 2>&1 || echo "Start fehlgeschlagen: $name"
  sleep $((wait * SLOW))
  xcrun simctl io "$DEV" screenshot --type=png "$OUT/$name.png" >/dev/null 2>&1
  # Noch alles schwarz? Dann war der Mac langsam
  local n; for n in 1 2 3 4 5 6; do
    [ "$(stat -f%z "$OUT/$name.png" 2>/dev/null || echo 0)" -lt 150000 ] || break
    sleep 5; xcrun simctl io "$DEV" screenshot --type=png "$OUT/$name.png" >/dev/null 2>&1
  done
}
shot 00-warm 6 -tab 0
# „[bilder 03 65 70]“ in der Commit-Nachricht macht nur diese Bilder
WANT=$(printf '%s' "${MSG:-}" | sed -nE 's/.*\[bilder ([0-9 ]+)\].*/\1/p' | head -1)
all=$(declare -f shot | sed '1s/shot/really/')
eval "$all"
shot() { [ -z "$WANT" ] || [[ " $WANT " == *" ${1%%-*} "* ]] || return 0; really "$@"; }
for l in ci/list.sh ci/neu/*.sh; do [ -f "$l" ] && source "$l"; done
# Abstürze einsammeln
find ~/Library/Logs/DiagnosticReports -name 'Ascend*' -newer "$APP/Info.plist" -exec cp {} "$OUT/" \; 2>/dev/null
ls "$OUT"
