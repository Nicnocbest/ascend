import XCTest

/// Tippt die App einmal komplett durch, so wie du es beim ersten Mal machst.
final class FlowTests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() { continueAfterFailure = false }

    private func launch(_ args: [String] = []) {
        app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(de)", "-AppleLocale", "de_DE"] + args
        app.launch()
        addUIInterruptionMonitor(withDescription: "System") { a in
            for t in ["Erlauben", "Allow", "OK"] where a.buttons[t].exists { a.buttons[t].tap(); return true }
            return false
        }
    }

    private func tap(_ name: String, _ line: UInt = #line) {
        let b = app.buttons[name].firstMatch
        XCTAssert(b.waitForExistence(timeout: 6), "\(name) fehlt", line: line)
        b.tap()
    }

    private func shot(_ name: String) {
        let a = XCTAttachment(screenshot: app.screenshot())
        a.name = name
        a.lifetime = .keepAlways
        add(a)
    }

    func testFirstDay() {
        launch()
        // Einführung
        tap("Los geht's")
        tap("Weiter")
        // Reihen: Fußball, Training, Papa
        app.buttons.matching(identifier: "Freitag").element(boundBy: 0).tap()
        XCTAssert(app.buttons.matching(identifier: "Freitag").element(boundBy: 0).isSelected, "Freitags Fußball")
        XCTAssert(app.buttons.matching(identifier: "Freitag").element(boundBy: 1).isSelected, "Freitags trotzdem Training")
        app.buttons.matching(identifier: "Samstag").element(boundBy: 2).tap()
        XCTAssert(app.buttons.matching(identifier: "Samstag").element(boundBy: 2).isSelected, "Samstag bei Papa")
        shot("woche")
        tap("Weiter")
        app.buttons.matching(identifier: "Mehr").element(boundBy: 0).tap() // Bankdrücken 20 kg
        XCTAssert(app.staticTexts["20"].waitForExistence(timeout: 3), "Gewicht lässt sich ändern")
        tap("Weiter")
        tap("Weiter")
        // Face ID aus, sonst fragt der Simulator beim Neustart nach dem Code
        app.switches.element(boundBy: 0).coordinate(withNormalizedOffset: .init(dx: 0.92, dy: 0.5)).tap()
        tap("Fertig")

        // Home
        let creatine = app.buttons.containing(.staticText, identifier: "Kreatin").firstMatch
        XCTAssert(creatine.waitForExistence(timeout: 6), "Home erscheint")
        creatine.tap()
        XCTAssertEqual(creatine.value as? String, "Erledigt")
        shot("home")

        // Neu starten: Haken ist noch da
        sleep(1)
        app.terminate()
        launch()
        XCTAssert(creatine.waitForExistence(timeout: 6), "Einführung kommt nicht nochmal")
        XCTAssertEqual(creatine.value as? String, "Erledigt", "Haken gespeichert")

        // Training: Ort umstellen, Übung ansehen, durchtrainieren
        app.tabBars.buttons["Training"].tap()
        if !app.buttons["Training starten"].waitForExistence(timeout: 3) { tap("Trotzdem trainieren") }
        app.buttons["Papa"].firstMatch.tap()
        shot("papa")
        app.buttons["Zuhause"].firstMatch.tap()
        app.buttons.containing(.staticText, identifier: "Bankdrücken").firstMatch.tap()
        XCTAssert(app.staticTexts["Häufiger Fehler"].waitForExistence(timeout: 4), "Erklärung öffnet sich")
        app.buttons["Fertig"].firstMatch.tap()

        tap("Training starten")
        app.tap() // löst die Frage nach Mitteilungen auf, falls sie da ist
        tap("Ohne Aufwärmen")
        for s in 1...2 {
            tap("Satz fertig")
            XCTAssert(app.staticTexts["Pause"].waitForExistence(timeout: 4), "Pause nach Satz \(s)")
            if s == 1 { shot("pause") }
            tap("Weiter")
        }
        // Abbrechen und später weitermachen
        tap("Beenden")
        tap("Später weitermachen")
        tap("Training fortsetzen")
        XCTAssert(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Satz 3 von'")).firstMatch.waitForExistence(timeout: 4), "Macht bei Satz 3 weiter")
        for _ in 0..<40 {
            if app.staticTexts["Geschafft"].exists { break }
            if app.buttons["Weiter"].exists { app.buttons["Weiter"].tap() }
            else if app.buttons["Satz fertig"].exists { app.buttons["Satz fertig"].tap() }
            else if app.buttons["Los"].exists {
                app.buttons["Los"].tap()
                // Auf langsamen Rechnern ist die Zeit um, bevor der Test wirklich tippt. Dann trifft er die Stelle, nicht den Knopf.
                let stop = app.buttons["Stopp"]
                if stop.waitForExistence(timeout: 6) {
                    let f = stop.frame
                    app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: f.midX, dy: f.midY)).tap()
                }
            }
        }
        XCTAssert(app.staticTexts["Geschafft"].waitForExistence(timeout: 5), "Training zu Ende")
        app.buttons["Bankdrücken"].firstMatch.tap() // Schulter hat gezwickt
        XCTAssert(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'bis es zweimal ruhig bleibt'")).firstMatch.waitForExistence(timeout: 3), "Schulter senkt das Gewicht")
        shot("ende")
        tap("Speichern")
        XCTAssert(app.staticTexts["Heute geschafft"].waitForExistence(timeout: 5), "Training gespeichert")

        // Journey und Report öffnen sich ohne Daten
        app.tabBars.buttons["Journey"].tap()
        XCTAssert(app.staticTexts["Mod Cut"].waitForExistence(timeout: 4))
        app.tabBars.buttons["Report"].tap()
        XCTAssert(app.staticTexts["Was ansteht"].waitForExistence(timeout: 4) || app.staticTexts["Report"].exists)
        shot("report")

        // Das erste Training wird auf Home einmal gefeiert
        app.tabBars.buttons["Home"].tap()
        XCTAssert(app.staticTexts["Erstes Training"].waitForExistence(timeout: 20), "Das erste Abzeichen")
        shot("feier")
        tap("Weiter")

        // Fitbit von Hand
        tap("Einstellungen")
        XCTAssert(app.staticTexts["Erinnerungen"].waitForExistence(timeout: 4), "Einstellungen offen")
        app.collectionViews.buttons["Fitbit verbinden"].firstMatch.tap()
        XCTAssert(app.buttons["Mit Apple Health verbinden"].waitForExistence(timeout: 4), "Fitbit-Seite offen")
        app.swipeUp()
        tap("Eintragen")
        XCTAssert(app.buttons["Eingetragen"].waitForExistence(timeout: 3), "Werte von Hand")
        app.navigationBars.buttons.element(boundBy: 0).tap()
        app.buttons["Fertig"].firstMatch.tap()
        let form = app.buttons["Tagesform"].firstMatch
        XCTAssert(form.waitForExistence(timeout: 5), "Tagesform steht auf Home")
        XCTAssert(form.label.contains("8:00"), "Schlaf steht in der Tagesform: \(form.label)")
        shot("home2")
    }

    /// Morgens: Schlaf einstellen, Tagesform ansehen, lockerer machen, im Training wiederfinden
    func testMorning() {
        launch(["-demo", "-tab", "0", "-night", "none", "-today", "2026-12-23"])
        let ruler = app.otherElements["Schlaf"].firstMatch
        XCTAssert(ruler.waitForExistence(timeout: 8), "Maßband ist da")
        ruler.coordinate(withNormalizedOffset: .init(dx: 0.57, dy: 0.5)).press(forDuration: 0.1, thenDragTo: ruler.coordinate(withNormalizedOffset: .init(dx: 0.7, dy: 0.5)))
        XCTAssert(app.staticTexts["9:00"].waitForExistence(timeout: 3), "Neun Stunden eingestellt: \(ruler.value ?? "")")
        tap("Übernehmen")
        let form = app.buttons["Tagesform"].firstMatch
        XCTAssert(form.waitForExistence(timeout: 5), "Tagesform erscheint")
        XCTAssert(app.buttons["Voll"].firstMatch.isSelected, "Nach neun Stunden ist viel drin")
        shot("morgen")
        app.buttons["Locker"].firstMatch.tap()
        XCTAssert(app.buttons["Locker"].firstMatch.isSelected, "Lässt sich umstellen")
        XCTAssert(form.label.contains("Selbst gewählt"), "Steht als eigene Wahl da: \(form.label)")
        form.tap()
        XCTAssert(app.staticTexts["Belastung"].waitForExistence(timeout: 4), "Einzelheiten öffnen sich")
        shot("tagesform")
        app.buttons["Fertig"].firstMatch.tap()
        app.tabBars.buttons["Training"].tap()
        XCTAssert(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'ein Satz weniger'")).firstMatch.waitForExistence(timeout: 4)
            || app.buttons.matching(NSPredicate(format: "label CONTAINS 'ein Satz weniger'")).firstMatch.exists, "Training ist leichter")
        shot("locker")
        // Der Weg bis zum Zieltag
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Woche ' OR label BEGINSWITH 'Leichte Woche'")).firstMatch.tap()
        XCTAssert(app.staticTexts["So wirst du stärker"].waitForExistence(timeout: 4), "Ausblick öffnet sich")
        shot("weg")
    }

    /// „Werde ich krank?“ aufmachen, krank melden, im Plan ist Pause, wieder fit
    func testSick() {
        launch(["-demo", "-tab", "0", "-today", "2026-12-23"])
        let row = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Werde ich krank?'")).firstMatch
        XCTAssert(row.waitForExistence(timeout: 8), "Die Zeile steht immer auf Home")
        row.tap()
        XCTAssert(app.staticTexts["Deine letzten 14 Nächte"].waitForExistence(timeout: 5), "Die Seite dahinter geht auf")
        shot("krank-seite")
        app.swipeUp()
        tap("Ich bin krank")
        XCTAssert(app.buttons["Ich bin wieder fit"].firstMatch.waitForExistence(timeout: 4), "Krank gemeldet")
        tap("Fertig")
        app.tabBars.buttons["Training"].tap()
        XCTAssert(app.staticTexts["Ruh dich aus"].firstMatch.waitForExistence(timeout: 5), "Im Plan ist Pause")
        XCTAssertFalse(app.buttons["Training starten"].exists, "Kein Training, solange du krank bist")
        shot("krank-plan")
        app.buttons["Ich bin wieder fit"].firstMatch.tap()
        XCTAssert(app.buttons["Training starten"].waitForExistence(timeout: 5), "Am selben Tag zurückgenommen: alles wie vorher")
    }

    /// Mitteilungen erlauben, falls iOS danach fragt
    private func allow() {
        let s = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        for t in ["Allow", "Erlauben"] where s.buttons[t].waitForExistence(timeout: 3) { s.buttons[t].tap(); return }
    }

    /// Pflege einrichten, einmal Schritt für Schritt durchgehen, dann kommt das Augenserum an
    func testCare() {
        launch(["-demo", "-tab", "0", "-care", "none", "-today", "2026-12-23"])
        let start = app.buttons.containing(.staticText, identifier: "Pflege einrichten").firstMatch
        XCTAssert(start.waitForExistence(timeout: 8), "Lädt zum Einrichten ein")
        start.tap()
        XCTAssert(app.staticTexts["Deine Pflege"].waitForExistence(timeout: 5), "Einrichten öffnet sich")
        shot("pflege-einrichten")
        tap("Einrichten")
        allow()
        let care = app.buttons.containing(.staticText, identifier: "Pflege").firstMatch
        XCTAssert(care.waitForExistence(timeout: 6), "Pflege steht auf Home")
        XCTAssertEqual(care.value as? String, "Offen")
        care.tap()
        XCTAssert(app.staticTexts["Mit Wasser waschen"].waitForExistence(timeout: 5), "Morgens erst mal nur Wasser")
        shot("pflege-waschen")
        tap("Los")
        sleep(2)
        shot("pflege-zaehler")
        tap("Weiter")
        XCTAssert(app.staticTexts["Jetzt abtupfen"].waitForExistence(timeout: 4), "Nach dem Zähler abtupfen")
        tap("Weiter")
        XCTAssert(app.staticTexts["Kühlen"].waitForExistence(timeout: 4), "Dann kühlen")
        shot("pflege-kuehlen")
        tap("Ohne Timer weiter")
        XCTAssert(app.staticTexts["CeraVe Feuchtigkeitslotion"].waitForExistence(timeout: 4), "Dann eincremen, mit dem Namen der Creme")
        tap("Weiter")
        XCTAssert(app.staticTexts["Ausstreichen"].waitForExistence(timeout: 4), "Zum Schluss ausstreichen")
        shot("pflege-ausstreichen")
        tap("Ohne Timer weiter")
        XCTAssert(app.staticTexts["Geschafft"].waitForExistence(timeout: 3), "Geschafft")
        XCTAssert(care.waitForExistence(timeout: 6), "Zurück auf Home")
        sleep(1)
        XCTAssertEqual(care.value as? String, "Erledigt", "Haken ist drin")
        shot("pflege-haken")
        // Ein paar Tage später ist das Serum da
        app.terminate()
        launch(["-demo", "-tab", "0", "-care", "ask", "-today", "2026-12-23"])
        XCTAssert(app.staticTexts["Ist dein Augenserum da?"].waitForExistence(timeout: 8), "Fragt nach dem Serum")
        tap("Ja, ist da")
        XCTAssert(app.staticTexts["Das Serum ist jetzt in deiner Anleitung."].waitForExistence(timeout: 4), "Serum ist drin")
        care.tap()
        XCTAssert(app.staticTexts["Mit Wasser waschen"].waitForExistence(timeout: 5), "Anleitung geht auf")
        tap("Ohne Timer weiter")
        XCTAssert(app.staticTexts["Kühlen"].waitForExistence(timeout: 4), "Erst kühlen")
        tap("Ohne Timer weiter")
        XCTAssert(app.staticTexts["Augenserum"].waitForExistence(timeout: 4), "Dann kommt das Serum")
        shot("pflege-serum")
        // Nach dem Foto geht es direkt in die Anleitung
        app.terminate()
        launch(["-demo", "-tab", "0", "-today", "2026-12-23", "-open", "face", "-stage", "saved"])
        tap("Weiter zur Pflege")
        XCTAssert(app.staticTexts["Mit Wasser waschen"].waitForExistence(timeout: 6), "Pflege öffnet sich nach der Kamera")
    }

    /// Vorschlag tauschen, Mahlzeit wechseln, Zettel und Auswahl öffnen
    func testFood() {
        launch(["-demo", "-tab", "0", "-hour", "12", "-today", "2026-12-23"])
        let row = app.buttons.containing(.staticText, identifier: "Essen").firstMatch
        XCTAssert(row.waitForExistence(timeout: 8), "Essen steht auf Home")
        row.tap()
        XCTAssert(app.staticTexts["Das brauchst du"].waitForExistence(timeout: 5), "Vorschlag öffnet sich")
        XCTAssert(app.buttons["Mittagessen"].firstMatch.isSelected, "Mittags ist das Mittagessen dran")
        shot("essen")
        tap("Andere Idee")
        sleep(1)
        shot("essen-getauscht")
        tap("Abendessen")
        XCTAssert(app.buttons["Abendessen"].firstMatch.isSelected, "Mahlzeit lässt sich wechseln")
        tap("Einkaufszettel")
        XCTAssert(app.staticTexts["Obst und Gemüse"].waitForExistence(timeout: 5), "Zettel öffnet sich")
        shot("einkaufszettel")
        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssert(app.staticTexts["Das brauchst du"].waitForExistence(timeout: 5), "Zurück zum Vorschlag")
        app.buttons["Fertig"].firstMatch.tap()
        XCTAssert(row.waitForExistence(timeout: 5), "Zurück auf Home")
    }

    /// Haltung: einmessen, messen, Pause, Übungen, und am Rückentag steht das Rudern dabei
    func testPosture() {
        launch(["-demo", "-tab", "0", "-posture", "fit", "-today", "2026-12-23"])
        let row = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Haltung'")).firstMatch
        XCTAssert(row.waitForExistence(timeout: 8), "Haltung steht auf Home")
        app.swipeUp()
        row.tap()
        XCTAssert(app.staticTexts["Wie gerade sitzt du?"].waitForExistence(timeout: 5), "Lädt zum Einmessen ein")
        shot("haltung-neu")
        tap("Einmessen")
        XCTAssert(app.staticTexts["AirPods sind da"].waitForExistence(timeout: 5), "Werte kommen an")
        tap("Los")
        // Auf langsamen Rechnern kommen zu wenige Werte an. Dann nochmal, wie am iPhone auch.
        for _ in 0..<5 where !app.staticTexts["Jetzt krumm"].waitForExistence(timeout: 12) {
            if app.staticTexts["Das hat nicht geklappt"].exists { tap("Los") }
        }
        for _ in 0..<4 where !app.buttons["Nochmal"].waitForExistence(timeout: 14) {
            if app.staticTexts["Das hat nicht geklappt"].exists { tap("Los") }
        }
        XCTAssert(app.buttons["Nochmal"].exists, "Eingemessen")
        shot("haltung-eingemessen")
        tap("Starten")
        XCTAssert(app.staticTexts["Gerade"].waitForExistence(timeout: 6), "Misst")
        shot("haltung-misst")
        tap("Pause")
        tap("15 Minuten")
        tap("Weiter")
        XCTAssert(app.staticTexts["Gerade"].waitForExistence(timeout: 6), "Nach der Pause geht es weiter")
        tap("Beenden")
        XCTAssert(app.buttons["Starten"].waitForExistence(timeout: 4), "Beendet")
        app.swipeUp()
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Warnung,'")).firstMatch.tap()
        tap("Streng")
        XCTAssert(app.buttons["Streng"].isSelected, "Strenge lässt sich ändern")
        shot("haltung-warnung")
        app.navigationBars.buttons.element(boundBy: 0).tap()
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Drei Minuten'")).firstMatch.tap()
        XCTAssert(app.staticTexts["Katze und Kuh"].waitForExistence(timeout: 5), "Übungen fangen an")
        shot("haltung-uebung")
        for _ in 0..<4 { tap("Weiter") }
        XCTAssert(app.buttons.matching(NSPredicate(format: "label CONTAINS 'Heute schon gemacht'")).firstMatch.waitForExistence(timeout: 5), "Übungen zählen")
        // Viel krumm gesessen: mehr Rudern am Rückentag
        app.terminate()
        launch(["-demo", "-tab", "1", "-share", "0.5", "-today", "2026-12-23"])
        XCTAssert(app.buttons.matching(NSPredicate(format: "label CONTAINS 'Wegen deiner Haltung'")).firstMatch.waitForExistence(timeout: 8), "Steht im Training dabei")
        shot("haltung-rudern")
    }

    /// Haut: Seite öffnen, Ringe aus und an, ein anderer Tag, was gestern war, löschen abbrechen, zurück. Danach die Kamera umschalten
    func testSkin() {
        func starts(_ t: String) -> NSPredicate { NSPredicate(format: "label BEGINSWITH %@", t) }
        launch(["-demo", "-tab", "0", "-skin", "20", "-today", "2026-12-23"])
        let row = app.buttons.matching(starts("Haut, ")).firstMatch
        XCTAssert(row.waitForExistence(timeout: 8), "Haut steht auf Home")
        XCTAssert(row.label.contains("3 Pickel"), "Zeile sagt, was zu sehen war: \(row.label)")
        if !row.isHittable { app.swipeUp() }
        row.tap()
        let photo = app.descendants(matching: .any).matching(starts("Foto von ganz nah")).firstMatch
        XCTAssert(photo.waitForExistence(timeout: 5), "Seite öffnet sich mit dem Foto")
        XCTAssert(photo.label.contains("Heute"), "Oben steht das von heute: \(photo.label)")
        shot("haut")
        tap("Ringe ausblenden")
        XCTAssert(app.buttons["Ringe zeigen"].waitForExistence(timeout: 3), "Ringe sind aus")
        shot("haut-ohne-ringe")
        tap("Ringe zeigen")
        app.swipeUp()
        let bar = app.buttons["20. Dezember"].firstMatch
        XCTAssert(bar.waitForExistence(timeout: 4), "Säule vom 20. Dezember")
        bar.tap()
        XCTAssert(bar.isSelected, "Säule ist gewählt")
        XCTAssert(photo.label.contains("20. Dezember"), "Oben steht das Foto von dem Tag: \(photo.label)")
        shot("haut-verlauf")
        app.swipeUp()
        app.swipeUp()
        let sweet = app.buttons["Viel Süßes"].firstMatch, salty = app.buttons["Spät und salzig"].firstMatch
        XCTAssert(sweet.waitForExistence(timeout: 4), "Was war gestern?")
        XCTAssert(sweet.isSelected && !salty.isSelected, "Eins ist schon an")
        sweet.tap()
        salty.tap()
        XCTAssert(!sweet.isSelected && salty.isSelected, "An- und ausschalten")
        shot("haut-gestern")
        app.swipeUp()
        tap("Dieses Foto löschen")
        XCTAssert(app.buttons["Löschen"].waitForExistence(timeout: 3), "Fragt nach")
        tap("Abbrechen")
        tap("Fertig")
        XCTAssert(row.waitForExistence(timeout: 5), "Zurück auf Home")
        // Rückkamera oder Selfie
        app.terminate()
        launch(["-demo", "-tab", "0", "-open", "face", "-today", "2026-12-23"])
        tap("Rückkamera")
        XCTAssert(app.staticTexts.matching(starts("Dreh das iPhone um")).firstMatch.waitForExistence(timeout: 5), "Sagt, wie man sie hält")
        shot("rueckkamera")
        tap("Selfie")
        XCTAssert(app.buttons["Rückkamera"].waitForExistence(timeout: 5), "Und wieder zurück")
    }

    func testDadDaysEveryWeek() {
        // Die App fragt einmal pro Woche nach den Papa-Tagen
        launch(["-demo", "-tab", "0", "-ask", "1"])
        let ask = app.buttons.containing(.staticText, identifier: "Papa-Tage").firstMatch
        XCTAssert(ask.waitForExistence(timeout: 6), "Frage erscheint")
        ask.tap()
        XCTAssert(app.staticTexts["Nächste Woche"].waitForExistence(timeout: 4))
        let monday = app.buttons.matching(identifier: "Montag").element(boundBy: 1)
        let before = monday.isSelected
        monday.tap()
        XCTAssertNotEqual(monday.isSelected, before, "Tag lässt sich umstellen")
        shot("papatage")
        app.buttons["Fertig"].firstMatch.tap()
        XCTAssert(ask.waitForNonExistence(timeout: 4), "Frage ist beantwortet")
    }

    func testHealthIsBlockedGracefully() {
        // Ohne Berechtigung (wie bei AltStore) darf nichts abstürzen
        launch(["-demo", "-tab", "0", "-open", "settings"])
        app.buttons["Fitbit verbinden"].firstMatch.tap()
        tap("Mit Apple Health verbinden")
        sleep(3)
        XCTAssertEqual(app.state, .runningForeground)
        shot("health")
    }

    /// Journey: schieben, nah ran, nebeneinander, Startfoto wählen, spiegeln, Zeitraffer
    func testCompareSlider() {
        launch(["-demo", "-tab", "2", "-done", "1", "-today", "2026-12-24"])
        let c = app.otherElements.matching(NSPredicate(format: "label BEGINSWITH 'Vergleich'")).firstMatch
        XCTAssert(c.waitForExistence(timeout: 6), "Vergleich ist da")
        XCTAssert(c.label.contains("9. März 2025") && c.label.contains("Heute"), "Links das alte, rechts das von heute: \(c.label)")
        c.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.5)).press(forDuration: 0.1, thenDragTo: c.coordinate(withNormalizedOffset: .init(dx: 0.15, dy: 0.5)))
        shot("slider")
        tap("Nebeneinander zeigen")
        XCTAssert(app.buttons["Übereinander zeigen"].waitForExistence(timeout: 3), "Liegen nebeneinander")
        let eyes = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Augenringe' AND label CONTAINS 'Anfang'")).firstMatch
        XCTAssert(eyes.waitForExistence(timeout: 3), "Zeile für die Augenringe")
        eyes.tap()
        sleep(1)
        XCTAssert(eyes.isSelected, "Fährt an die Augen heran")
        shot("augen")
        tap("Augenringe, wieder ganzes Bild")
        sleep(1)
        XCTAssertFalse(eyes.isSelected, "Und wieder zurück")
        tap("Startfoto")
        tap("Erstes App-Foto")
        sleep(1)
        XCTAssertFalse(c.label.contains("2025"), "Links steht jetzt das erste App-Foto: \(c.label)")
        tap("Startfoto")
        tap("Foto von 2025")
        sleep(1)
        tap("Startfoto")
        tap("Altes Foto spiegeln")
        sleep(1)
        XCTAssert(c.exists && c.label.contains("9. März 2025"), "Vergleich steht nach dem Spiegeln noch da")
        shot("gespiegelt")
        tap("Übereinander zeigen")
        // Seiten: noch leer
        tap("Links")
        XCTAssert(app.buttons["Beide Seiten aufnehmen"].waitForExistence(timeout: 4), "Lädt ein, beide Seiten zu machen")
        shot("links-leer")
        tap("Vorne")
        tap("Zeitraffer")
        tap("Als Video")
        XCTAssert(app.buttons["Video sichern"].waitForExistence(timeout: 30), "Zeitraffer wird zum Video")
    }

    /// Misst Ascend weiter, wenn es nicht offen ist? Der Simulator legt Apps im Hintergrund genauso schlafen wie das iPhone.
    /// Einmal ohne Ton zum Vergleich, dann mit. Auf der Haltungsseite bewegt sich die Figur, das wäre für langsame Rechner zu viel.
    func testBackground() {
        for sound in [false, true] {
            launch(["-demo", "-tab", "1", "-posture", "turn", "-share", "0.64", "-always", "1", "-today", "2026-12-23"] + (sound ? ["-audio", "1"] : []))
            XCTAssert(app.buttons["Training starten"].firstMatch.waitForExistence(timeout: 60), "Ascend ist offen")
            sleep(6)
            XCUIDevice.shared.press(.home)
            sleep(75)
            app.activate()
            sleep(5)
            app.terminate()
        }
        launch(["-demo", "-tab", "0", "-open", "posture-log", "-share", "0.64", "-today", "2026-12-23"])
        let lines = app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'wieder offen nach'"))
        XCTAssert(lines.firstMatch.waitForExistence(timeout: 60), "Steht im Protokoll")
        shot("protokoll")
        // Das Neueste steht oben. „… Ascend wieder offen nach 78 s, davon 77 s gemessen, Ton läuft“
        let texts = lines.allElementsBoundByIndex.map(\.label)
        print("Protokoll:", texts)
        let n = (texts.first ?? "").split { !$0.isNumber }.compactMap { Int($0) }.suffix(2)
        XCTAssert(n.count == 2 && n[n.startIndex] > 60 && n[n.startIndex + 1] >= n[n.startIndex] - 10, "\(texts)")
        XCTAssert(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'mit Mitteilung'")).firstMatch.exists, "Hat im Hintergrund gewarnt")
    }

    /// Der Wecker: einschalten, Zeit, nur morgen anders. Die Zeiten ändern auch die Schlafseite.
    func testWake() {
        launch(["-demo", "-tab", "0", "-open", "sleep", "-today", "2027-01-20", "-hour", "20"])
        let row = app.buttons.containing(.staticText, identifier: "Wecker").firstMatch
        for _ in 0..<6 where !row.isHittable { app.swipeUp() }
        row.tap()
        XCTAssert(app.staticTexts["Kein Wecker"].firstMatch.waitForExistence(timeout: 20), "Noch aus")
        shot("wecker-aus")
        app.switches["Schultage"].firstMatch.coordinate(withNormalizedOffset: .init(dx: 0.8, dy: 0.5)).tap()
        func says(_ text: String) -> XCUIElement { app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", text)).firstMatch }
        let head = says("Morgen klingelt es um")
        XCTAssert(head.waitForExistence(timeout: 20), "Klingelt morgen")
        shot("wecker-an")
        app.buttons["Nur dieses Mal"].firstMatch.tap()
        tap("Kein Wecker")
        XCTAssert(says("Freitag klingelt es um").waitForExistence(timeout: 20), "Morgen fällt aus")
        app.buttons["Nur dieses Mal"].firstMatch.tap()
        tap("Andere Zeit")
        XCTAssert(head.waitForExistence(timeout: 20), "Morgen zu einer anderen Zeit")
        shot("wecker-anders")
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssert(app.staticTexts["Nur dieses Mal, der Wecker klingelt dann."].waitForExistence(timeout: 20), "Steht auch auf der Schlafseite")
        shot("wecker-schlaf")
    }

    /// Klingelt er wirklich? iOS zeigt ihn selbst an, ohne eine Erweiterung in Ascend. Erst zur Probe, dann richtig, mit „Noch 9 Minuten“.
    func testAlarm() {
        launch(["-demo", "-tab", "0", "-open", "wake", "-alarm", "1", "-ring", "100"])
        let home = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        func find(_ text: String) -> XCUIElement { home.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch }
        func snap(_ name: String) {
            let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
            a.name = name
            a.lifetime = .keepAlways
            add(a)
        }
        tap("In 10 Sekunden testen")
        let ask = home.buttons.matching(NSPredicate(format: "label IN {'Erlauben', 'Allow'}")).firstMatch
        if ask.waitForExistence(timeout: 20) { snap("wecker-frage"); ask.tap() }
        XCTAssert(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Sperr jetzt'")).firstMatch.waitForExistence(timeout: 20), "iOS hat ihn angenommen: \(app.alerts.firstMatch.label)")
        XCUIDevice.shared.press(.home)
        let rang = find("So klingelt es").waitForExistence(timeout: 40)
        snap("wecker-probe")
        XCTAssert(rang, "Klingelt zur Probe: \(home.debugDescription.prefix(6000))")
        let stop = home.buttons.matching(NSPredicate(format: "label IN {'Stopp', 'Stop', 'Aus', 'Beenden'}")).firstMatch
        if stop.waitForExistence(timeout: 5) { stop.tap() }

        // Der richtige, spätestens nach knapp drei Minuten
        let real = find("Guten Morgen").waitForExistence(timeout: 180)
        snap("wecker-klingelt")
        XCTAssert(real, "Klingelt: \(home.debugDescription.prefix(6000))")
        let nap = find("Noch 9 Minuten")
        XCTAssert(nap.waitForExistence(timeout: 5), "Mit Nachschlafen: \(home.debugDescription.prefix(6000))")
        nap.tap()
        sleep(5)
        app.activate()
        XCTAssert(app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Nochmal klingelt es um'")).firstMatch.waitForExistence(timeout: 20), "Klingelt in neun Minuten nochmal")
        snap("wecker-nochmal")
        tap("Ich bin wach")
        XCTAssert(app.staticTexts["Kein Wecker"].waitForExistence(timeout: 20), "Und ist dann aus")
    }

    /// Level: vom Berg auf Home zur Seite, alle Berge, eine Münze. Ein neuer Berg wird genau einmal gefeiert, und nach dem Training stehen die Höhenmeter da
    func testLevel() {
        func starts(_ t: String) -> NSPredicate { NSPredicate(format: "label BEGINSWITH %@", t) }
        launch(["-demo", "-tab", "0", "-done", "1", "-today", "2026-12-23"])
        let spot = app.buttons.matching(starts("Level ")).firstMatch
        XCTAssert(spot.waitForExistence(timeout: 20), "Einstieg steht auf Home")
        XCTAssert(spot.label.contains("noch"), "Und sagt, wie weit es ist: \(spot.label)")
        spot.tap()
        let peaks = app.buttons.matching(starts("Alle Berge")).firstMatch
        XCTAssert(peaks.waitForExistence(timeout: 20), "Seite öffnet sich")
        XCTAssert(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'Tage am Stück'")).firstMatch.exists, "Serie steht da")
        sleep(2)
        shot("level")
        peaks.tap()
        let first = app.descendants(matching: .any).matching(starts("Drachenfels")).firstMatch
        XCTAssert(first.waitForExistence(timeout: 20), "Alle Berge der Reihe nach")
        shot("level-berge")
        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssert(peaks.waitForExistence(timeout: 20), "Wieder zurück")
        // Eine Münze antippen, oben auf den dunklen Teil tippen schließt sie wieder
        let coin = app.buttons["10 Trainings"].firstMatch
        for _ in 0..<6 where !coin.isHittable { app.swipeUp() }
        shot("level-abzeichen")
        coin.tap()
        XCTAssert(app.staticTexts["10-mal angefangen und durchgezogen."].waitForExistence(timeout: 20), "Sagt, wofür es sie gab")
        sleep(1)
        shot("level-muenze")
        app.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.12)).tap()
        XCTAssert(app.staticTexts["10-mal angefangen und durchgezogen."].waitForNonExistence(timeout: 20), "Münze ist wieder zu")
        app.buttons["Fertig"].firstMatch.tap()
        XCTAssert(spot.waitForExistence(timeout: 20), "Zurück auf Home")
        // Ein neuer Berg
        app.terminate()
        launch(["-demo", "-tab", "0", "-done", "1", "-feast", "berg", "-today", "2026-12-23"])
        XCTAssert(app.staticTexts.matching(starts("Geschafft am ")).firstMatch.waitForExistence(timeout: 20), "Der neue Berg wird gefeiert")
        sleep(3)
        shot("level-feier")
        tap("Weiter")
        XCTAssert(spot.waitForExistence(timeout: 20), "Danach geht es auf Home weiter")
        XCTAssertFalse(app.buttons["Weiter"].waitForExistence(timeout: 6), "Und kommt nicht nochmal")
        // Trainingsende
        app.terminate()
        launch(["-demo", "-tab", "1", "-open", "workout-end", "-today", "2026-12-23"])
        XCTAssert(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH '+' AND label CONTAINS 'Gipfel'")).firstMatch.waitForExistence(timeout: 20), "Höhenmeter stehen unter „Geschafft“")
        shot("level-ende")
    }
}
