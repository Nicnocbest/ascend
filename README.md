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

- `Core/News.swift`: Texte und Zeiten. Morgens genau eine mit Ton: die Nacht und was noch offen ist, abhaken geht direkt dort. Parfüm kommt nach 25 Minuten nochmal, falls offen, das Foto eine Stunde nach dem Aufstehen, an Schultagen nachmittags.
- `Core/Rise.swift`: ab wann du als wach giltst. Die Nacht muss in Apple Health stehen, dazu ein entsperrtes iPhone oder frische Schritte. An freien Tagen ohne beides kommt nur eine leise Mitteilung, an Schultagen spätestens die zur eingestellten Uhrzeit.
- „Dringende Mitteilungen“ gibt es mit kostenloser Apple-ID nicht. Durch „Nicht stören“ kommt Ascend, wenn es dort einmal erlaubt ist (Einstellungen, „Auch bei Nicht stören“).
- `Core/Bedtime.swift`: Schlafenszeit, 45 Minuten vorher eine Mitteilung. In den letzten vier Ferientagen geht es jeden Morgen etwas früher raus.
- `Services/Background.swift`: Apple Health weckt die App, sobald eine neue Nacht oder ein Training da ist
- `Core/HealthBaseline.swift`, `Core/Ill.swift`: „Werde ich krank?“ ab der sechsten Nacht

**Wecker** (iOS 26, AlarmKit)

- `Core/Wake.swift`: wann er klingelt und was bei iOS stehen soll. Die Uhrzeiten sind dieselben wie auf der Schlafseite. Art und Zeitpunkt stecken in der Kennung, so braucht es keine zweite Liste.
- `Services/AlarmService.swift`: gleicht das mit iOS ab, immer acht Tage voraus, bei jedem Öffnen und jedes Mal, wenn iOS die App im Hintergrund weckt. Klingeln tut das iPhone selbst, auch bei Stumm und „Nicht stören“. Schlummern gibt es nicht. Ohne Aufgabe heißt Ausmachen „wach“, dann kommt die Morgen-Mitteilung sofort.
- Mit Aufgabe (`Wake.job`, `Wake.steps`) reicht Ausmachen nicht: Er klingelt nach 20 Sekunden wieder, bis alles geschafft ist, höchstens eine Dreiviertelstunde lang. Vorher bei iOS steht nur eine Reserve, denn klingeln mehrere übereinander, verstummen manchmal alle. Sagt iOS beim Ausmachen nicht Bescheid, merkt Ascend es im Hintergrund selbst, und beim nächsten Mal stehen zehn bereit (`Wake.spare`).
- „Raus aus dem Bett“: erst die Hose, dann im Bad der Strichcode vom Reiniger. `Services/ScanCamera.swift` schaut, `Core/Pants.swift` entscheidet. Hosen erkennt ein kleines lineares Modell (`Hose.bin`) auf den Bildmerkmalen von Apples Vision, gelernt aus freien Bildern von Open Images mit `ci/vision/hose.swift` und `ci/vision/hose.py`. Kein Bild wird gespeichert.
- `UI/TaskView.swift` führt durch die Schritte und liegt in einem eigenen Fenster über allem, auch über der Sperre. `Services/Ringer.swift` klingelt in der App weiter, bis du wirklich angefangen hast, und wieder, wenn 25 Sekunden nichts passiert.
- `Core/Lamp.swift`, `Services/LampLink.swift`, `Services/LampService.swift`: WiZ-Lampen direkt übers WLAN (UDP 38899, jede Adresse einzeln, denn Rundrufe erlaubt iOS nur mit Sondergenehmigung). Ist eine verbunden, hört der Wecker erst auf, wenn sie leuchtet. 20 Minuten vorher geht sie auf wie die Sonne, solange Ascend im Hintergrund läuft. Neue Lampen brauchen in der WiZ-App „Allow local“ und „Allow all controls“. Bei Papa bleibt sie außen vor.
- `Services/PushCamera.swift`, `Core/Push.swift`: Das iPhone liegt auf dem Boden, die Face-ID-Kamera misst nur den Abstand nach oben, auch im Dunkeln. Kein Bild, nichts wird gespeichert. Geht die Kamera nicht, zählt ein Tipp aufs Display.
- `ServiceTests/Wecker`: ein nachgebautes AlarmKit, das wirklich klingelt, und nachgebaute Lampen, die antworten wie echte. `ServiceTests/test.sh` spielt damit ganze Nächte durch.

**Ablauf und Sicherung**

- `Core/Expiry.swift`: Am Tag vor dem Ablauf um 17 Uhr erinnert eine Mitteilung ans Sichern, antippen öffnet `UI/BackupView.swift`. Bis es eine frische Sicherung gibt (`Settings.saved`), steht der Hinweis auch auf Home.

**Stimme im Training**

- `Core/Coach.swift`: was sie wann sagt. `Services/CoachService.swift`: die Uhr dazu, läuft auch bei gesperrtem iPhone weiter. Von allein nur mit Kopfhörern.
- `Core/Nod.swift`: liest aus der Drehrate der AirPods Nicken und Kopfschütteln, auch im Liegen und im Stütz. Wer zur Musik wippt, hört dazwischen nicht auf, deshalb zählt ein Nicken erst, wenn der Kopf danach kurz still hält.
- `Core/NodFlow.swift`: wann die Stimme „Geschafft?“ fragt und was ein Nicken gerade heißt. Zweimal nicken heißt immer fertig. `Services/NodService.swift` trägt ein und führt das Training auch bei gesperrtem iPhone weiter.

**Hologramm**

- `Core/Head.swift`: Der Kopf ist eine aufgeschnittene Rolle, je Stelle ein Abstand zur Mittelachse in Millimetern. So lassen sich zwei Scans Stelle für Stelle vergleichen, und eine Datei hat nur 300 KB.
- `Services/HeadScanner.swift`, `Core/HeadBuilder.swift`: setzt aus den Tiefenbildern der Face-ID-Kamera einen Kopf zusammen. ARKits Gesichtsnetz liegt oft ein paar Zentimeter neben der Tiefe, das gleicht jedes Bild für sich aus. Ob das Bild gespiegelt ankommt, findet es selbst heraus.
- Von hinten: Das iPhone steht, und der Mensch dreht sich davor einmal im Kreis. `HeadBuilder.closeTurn` legt die Bilder danach zusammen. Dabei hilft, dass Anfang und Ende bekannt sind, denn da ist das Gesicht zu sehen. Sind sich die Bilder nicht einig, bleibt es beim Scan von vorn. `Core/HeadGuide.swift` (`SpinGuide`) führt mit Stimme durch. Geprüft wird mit einem Lockenkopf (`HeadPlay.mop`).
- Was die Kamera nicht sieht, füllt der neutrale Kopf `Kopf.bin` auf (aus `Bust.bin`), dazu Haare in der Dicke, die daneben gemessen wurde.
- `Core/Hologram.swift` zeichnet die Punkte in reinem Swift, `UI/HologramView.swift` zeigt sie. Unter 2 Millimetern Unterschied leuchtet nichts, das ist Messrauschen.
- Gespeichert wird nur die Form, kein Foto (`Services/HeadVault.swift`). Ein Scan im Monat, pro Tag zählt der letzte.

**Journey**

- `Core/Story.swift`: links das Startfoto, rechts immer das neueste. Für beide Seiten zählen Fotos ab dem 24. Dezember 2026.
- `Core/Hair.swift`, `Core/ModCut.swift`: das Haarziel „Mittellanger Stufenschnitt mit Locken, kurzer Nacken“ mit gezeichnetem Kopf, Zeitleiste bis Ende März, Routine für Waschtage und Karte für den Friseur. Solange die Seiten wachsen, zeigt die Karte nur, was heute dran ist: Pony über die Augenbrauen, beim ersten Mal Stufen, Nacken. Alte Felder wie `modCut` bleiben in den Daten stehen. Die Erinnerungen dazu stehen in `News.hair`.
- `Services/Pictures.swift`: Bilder, die nur auf dem iPhone liegen (Vorlage, Fotos von Produkten). Liegt im Bundle ein Ordner `Produkte` mit `<Name>.png`, nimmt `ProductView` das, sonst zeichnet `Core/ProductDrawing.swift`. Echte Produktfotos gehören nicht ins Repo.
- `Core/Recap.swift`: der Rückblick am Monatsende
- Fotos werden nur gedreht und zugeschnitten, nie verzogen. `Core/Perspective.swift` und `Services/PhotoRepair.swift` rechnen einmalig die Fotos zurück, die Version 1.4 schmaler oder breiter gemacht hat.
- Prozente vergleichen die ersten mit den letzten Fotos und nur solche mit gleichmäßigem Licht (`FaceTrend`).

**Haut**

- `Core/Skin.swift`: rechnet mit dem Verhältnis von Rot zu Grün statt mit Farben, dadurch zählt die Haut und nicht die Lampe. Findet rote Bereiche, Pickel und Mitesser: dunkle Punkte und kleine helle Huckel auf Stirn, Nase und Kinn. Haare, Leberflecken und Sommersprossen zählen nicht. Es ist keine Diagnose, und je nach Licht sind es ein paar mehr oder weniger.
- `Core/SkinPlan.swift`: ab 15 Mitessern startet von allein ein Plan über zwölf Wochen. Er vergleicht nur scharfe Fotos mit freier Stirn, je drei vom Anfang und vom Ende. Sitzen viele auf der Stirn, steht einmal pro Woche der Kissenbezug auf Home. Die Schritte kommen aus der deutschen Akne-Leitlinie (August 2026) und stehen mit Quelle unter „Was die Studien sagen“.
- `Services/SkinRefresh.swift`: misst ältere Fotos einmal neu, wenn die Erkennung besser geworden ist (`SkinScan.current`)
- `Services/SkinAnalyzer.swift`: richtet das Foto von ganz nah aus. Die Kamera dafür leuchtet mit weißem Bildschirm.
- `Core/SkinTips.swift`: höchstens vier Tipps am Tag aus Haut, Schlaf, Training, Pflege und dem, was du abends antippst. Neben dem Plan nur zwei, und nichts doppelt.
- `Core/Contour.swift`: Seite „Definierteres Gesicht“. Keine Note, kein Körperfett.

**Haltung** (aus der eigenen App „Aufrecht“ übernommen, die braucht es nicht mehr)

- `Core/Posture.swift`: Neigung aus der Messung, wann gewarnt wird, Werte pro Tag, Rudern extra. Gemessen wird nur, wie weit der Kopf nach vorn kippt, nicht der Rücken.
- Grundlage sind die letzten 7 Tage, ab einer Stunde an zwei Tagen: ab 75 % gerade bleibt der Plan, darunter kommt am Rückentag ein Satz Rudern dazu, unter 60 % zwei. Nie mehr als 5 Sätze pro Übung, bei 5 Trainings pro Woche höchstens einer, gar keiner in leichten Trainings, bei Krankheit oder gereizter Schulter.
- `Services/PostureService.swift`: Ablauf, `HeadSensor.swift`: AirPods, `EarTone.swift`: Töne, Stimme und die unhörbar leise Spur, mit der es im Hintergrund weiterläuft. Während eines Trainings und im Liegen wird nicht gemessen. Hört es von allein auf, kommt eine Mitteilung.
- „Immer messen“ startet beim Öffnen und wartet dann auf die AirPods, beliebig lange. Den Ton darf iOS nur aus der offenen App starten, deshalb muss Ascend nach einem Neustart vom iPhone einmal auf.
- `Services/PostureLog.swift`: Protokoll der letzten 150 Ereignisse (Warnung einstellen, ganz unten). Dort steht, ob im Hintergrund gemessen wurde und ob der Ton lief.
- `UI/BustView.swift` zeichnet `Bust.bin` (Büste mit sieben Knochen, aus dem Grundmodell von MakeHuman, CC0). `UI/PostureView.swift` und `PostureFitView.swift` sind die Seite und das Einmessen.
- Studien: `Core/SciencePosture.swift`

**Pflege und Essen**

- `Core/Care.swift`: welche Schritte wann dran sind und mit welchem Produkt, Kühlen und Ausstreichen, Augenserum, Salicylsäure, Sonnencreme, Erinnerung zehn Minuten nach dem Training
- Zähne: erst die Mundspülung, dann zwei Minuten putzen, danach nur ausspucken. So rät es der britische Gesundheitsdienst NHS, sonst spült man das Fluorid der Zahnpasta wieder weg. `Core/MouthDrawing.swift` rechnet die 28 Zähne aus, `UI/MouthView.swift` zeichnet sie.
- Salicylsäure: drei Testabende am Unterarm wie bei The Ordinary beschrieben, oder gleich weiter, wenn du sie verträgst. Dann jeden dritten Abend auf die Nase, vorher nur Wasser.
- `Core/Food.swift`: vier Vorschläge am Tag, Tauschen, Einkaufszettel. Nichts wird gezählt, es gibt keine Kalorien und kein Körpergewicht.
- `Core/ScienceTraining.swift`, `ScienceFood.swift`, `ScienceSkin.swift`: die Studien dahinter, mit Link und dem Hinweis, wer mitgemacht hat

**Prüfen auf dem Server:** `[test]` in der Commit-Nachricht tippt die App im Simulator einmal durch, `[test testCare]` nur diesen Ablauf, `[messung]` prüft die Bilderkennung, `[bilder 01 65]` macht nur diese Screenshots, `[nur]` lässt den Bau weg und tippt nur durch, `[only]` macht gar nichts. `[intel]` weicht auf die älteren Macs aus, wenn die neuen belegt sind: zum Bauen gut, zum Durchtippen zu langsam.

Fotos und Werte liegen nur auf dem iPhone. In dieses Repo gehören keine.
