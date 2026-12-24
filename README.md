# Ascend

Nicolas' eigene App für Training, Gesicht, Körper und Schlaf bis zum 2. August 2027.

**IPA holen:** Jeder Push auf `main` baut eine neue. Unter *Actions*, letzter Lauf, *Ascend-IPA* herunterladen und entpacken.

**Aufs iPhone:** `pc/Ascend installieren.bat` doppelklicken. Daneben liegt der Ordner `Programm` mit `installieren.ps1`, `Ascend.ipa` und `plumesign.exe` (von [bitxeno/PlumeImpactor](https://github.com/bitxeno/PlumeImpactor)). Mit kostenloser Apple-ID läuft die App 7 Tage, danach einfach nochmal doppelklicken. Die Daten bleiben.

**Aufbau**

- `Ascend/Core`: Plan, Steigerung, Tagesform, Krank-Warnung, Messungen. Reines Swift, läuft auch ohne Xcode.
- `Ascend/Services`: Kamera, Apple Health, Speichern, Face ID, Sicherung
- `Ascend/UI`: die Screens
- `CoreTests`: `swiftc -swift-version 5 -O Ascend/Core/*.swift CoreTests/*.swift -o t && ./t`

**So wird das Training schwerer**

1. Nach jedem Training: alles geschafft heißt mehr Wiederholungen, danach mehr Gewicht.
2. Von Woche zu Woche: Vier Wochen lang kommen Sätze dazu, dann eine leichte Woche, dann schwerer von vorn.
3. Jeden Morgen: Schlaf, Ruhepuls und die letzten Tage ergeben die Tagesform. Locker, Normal oder Voll.

**Prüfen auf dem Server:** `[test]` in der Commit-Nachricht tippt die App im Simulator einmal durch, `[messung]` prüft die Bilderkennung, `[only]` baut nichts.

Fotos und Werte liegen nur auf dem iPhone. In dieses Repo gehören keine.
