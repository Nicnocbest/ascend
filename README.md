# Ascend

Nicolas' eigene App für Training, Gesicht, Körper und Schlaf bis zum 2. August 2027.

**IPA holen:** Jeder Push auf `main` baut eine neue. Unter *Actions*, letzter Lauf, *Ascend-IPA* herunterladen und entpacken.

**Aufbau**

- `Ascend/Core`: Plan, Steigerung, Krank-Warnung, Messungen. Reines Swift, läuft auch ohne Xcode.
- `Ascend/Services`: Kamera, Apple Health, Speichern, Face ID, Sicherung
- `Ascend/UI`: die Screens
- `CoreTests`: `swiftc -O Ascend/Core/*.swift CoreTests/main.swift -o t && ./t`

**Prüfen auf dem Server:** `[test]` in der Commit-Nachricht tippt die App im Simulator einmal durch, `[messung]` prüft die Bilderkennung.

Fotos und Werte liegen nur auf dem iPhone. In dieses Repo gehören keine.
