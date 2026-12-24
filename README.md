# Ascend

Nicolas' eigene App für Training, Gesicht, Körper und Schlaf bis zum 2. August 2027.

**IPA holen:** Jeder Push auf `main` baut eine neue. Unter *Actions*, letzter Lauf, *Ascend-IPA* herunterladen und entpacken.

**Aufs iPhone:** Neben den beiden `.bat`-Dateien liegt der Ordner `Programm` mit `installieren.ps1`, `Ascend.ipa`, `plumesign.exe` (von [bitxeno/PlumeImpactor](https://github.com/bitxeno/PlumeImpactor)) und `freischalten.exe`.

- `Ascend mit Apple Health.bat`: einmal mit der Apple-ID anmelden. Apple weist neue Anmeldungen seit Dezember 2026 etwa jedes zweite Mal ab (Fehler -29004), dann nochmal probieren.
- `Ascend installieren.bat`: nimmt die gespeicherte Anmeldung und spielt Ascend auf. Gibt Apple kein eigenes Zertifikat mehr her, schaltet es nur Apple Health für die App-ID frei und öffnet iloader. Das hat schon ein Zertifikat und übernimmt die Freischaltung.

`freischalten.exe` ist plumesign v2.7.1-patch.20 mit `pc/freischalten.patch`: `cargo build -p plumesign --release --target x86_64-pc-windows-gnu`.

Mit kostenloser Apple-ID läuft die App 7 Tage, danach einfach nochmal doppelklicken. Die Daten bleiben.

**Aufbau**

- `Ascend/Core`: Plan, Steigerung, Tagesform, Krank-Warnung, Messungen. Reines Swift, läuft auch ohne Xcode.
- `Ascend/Services`: Kamera, Apple Health, Speichern, Face ID, Sicherung
- `Ascend/UI`: die Screens
- `CoreTests`: `swiftc -swift-version 5 -O Ascend/Core/*.swift CoreTests/*.swift -o t && ./t`
- `ServiceTests/test.sh`: spielt die Messung mit den AirPods unter Linux durch, mit Hintergrund, Pause und Mitternacht
- `ci/linux/pruefen.sh`: prüft die ganze App ohne Mac gegen Attrappen, damit keine Bauminuten für Tippfehler draufgehen

**So wird das Training schwerer**

1. Nach jedem Training: alles geschafft heißt mehr Wiederholungen, danach mehr Gewicht.
2. Von Woche zu Woche: Vier Wochen lang kommen Sätze dazu, dann eine leichte Woche, dann schwerer von vorn. Jeder Muskel bekommt 12 bis 20 Sätze pro Woche.
3. Jeden Morgen: Schlaf, Ruhepuls und die letzten Tage ergeben die Tagesform. Locker, Normal oder Voll. Höchstens jedes dritte Training wird wegen einer schlechten Nacht locker.

Aufgelegt wird nur, was da ist: `Rack` in `Core/Records.swift` kennt die Scheiben, in den Einstellungen unter „Deine Scheiben“ lassen sie sich ändern. Davor kommt das Aufwärmen (`Core/Warmup.swift`), danach stehen neue Rekorde da.

**Mitteilungen**

- `Core/News.swift`: Texte und Zeiten. Morgens genau eine mit Ton: die Nacht und was noch offen ist, abhaken geht direkt dort. Parfüm kommt nach 25 Minuten nochmal, falls offen. An Wochenenden und in den Ferien (NRW) später.
- `Core/Bedtime.swift`: Schlafenszeit, 45 Minuten vorher eine Mitteilung. In den letzten vier Ferientagen geht es jeden Morgen etwas früher raus.
- `Services/Background.swift`: Apple Health weckt die App, sobald eine neue Nacht oder ein Training da ist
- `Core/HealthBaseline.swift`, `Core/Ill.swift`: „Werde ich krank?“ ab der sechsten Nacht

**Journey**

- `Core/Story.swift`: links das Startfoto, rechts immer das neueste. Für beide Seiten zählen Fotos ab dem 24. Dezember 2026.
- `Core/Hair.swift`, `Core/ModCut.swift`: der gezeichnete Kopf, die Etappen und die Karte für den Friseur
- `Core/Recap.swift`: der Rückblick am Monatsende

**Haltung** (aus der eigenen App „Aufrecht“ übernommen, die braucht es nicht mehr)

- `Core/Posture.swift`: Neigung aus der Messung, wann gewarnt wird, Werte pro Tag, Rudern extra. Gemessen wird nur, wie weit der Kopf nach vorn kippt, nicht der Rücken.
- Grundlage sind die letzten 7 Tage, ab einer Stunde an zwei Tagen: ab 75 % gerade bleibt der Plan, darunter kommt am Rückentag ein Satz Rudern dazu, unter 60 % zwei. Nie mehr als 5 Sätze pro Übung, bei 5 Trainings pro Woche höchstens einer, gar keiner in leichten Trainings, bei Krankheit oder gereizter Schulter.
- `Services/PostureService.swift`: Ablauf, `HeadSensor.swift`: AirPods, `EarTone.swift`: Töne, Stimme und die lautlose Spur, mit der es im Hintergrund weiterläuft. Während eines Trainings und im Liegen wird nicht gemessen. Hört es von allein auf, kommt eine Mitteilung.
- `UI/BustView.swift` zeichnet `Bust.bin` (Büste mit sieben Knochen, aus dem Grundmodell von MakeHuman, CC0). `UI/PostureView.swift` und `PostureFitView.swift` sind die Seite und das Einmessen.
- Studien: `Core/SciencePosture.swift`

**Pflege und Essen**

- `Core/Care.swift`: welche Schritte wann dran sind, Augenserum, Sonnencreme, Erinnerung zehn Minuten nach dem Training
- `Core/Food.swift`: vier Vorschläge am Tag, Tauschen, Einkaufszettel. Nichts wird gezählt, es gibt keine Kalorien und kein Körpergewicht.
- `Core/ScienceTraining.swift`, `ScienceFood.swift`, `ScienceSkin.swift`: die Studien dahinter, mit Link und dem Hinweis, wer mitgemacht hat

**Prüfen auf dem Server:** `[test]` in der Commit-Nachricht tippt die App im Simulator einmal durch, `[messung]` prüft die Bilderkennung, `[bilder 01 65]` macht nur diese Screenshots, `[only]` baut nichts.

Fotos und Werte liegen nur auf dem iPhone. In dieses Repo gehören keine.
