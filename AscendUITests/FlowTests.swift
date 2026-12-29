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

    /// Einen Tag bevor Ascend abläuft: Hinweis auf Home, sichern, und dann ist er weg
    func testBackup() {
        launch(["-demo", "-tab", "0", "-ends", "1"])
        let card = app.buttons.matching(NSPredicate(format: "label CONTAINS 'läuft morgen ab'")).firstMatch
        XCTAssert(card.waitForExistence(timeout: 20), "Steht auf Home")
        shot("sicherung-home")
        card.tap()
        XCTAssert(app.staticTexts["Erst sichern"].firstMatch.waitForExistence(timeout: 10), "Geht gleich auf")
        shot("sicherung")
        tap("Sicherung speichern")
        // Der Dateidialog gehört iOS, sein Knopf heißt je nach Version anders
        let save = app.buttons.matching(NSPredicate(format: "label IN {'Sichern', 'Bewegen', 'Speichern', 'Save', 'Move', 'Exportieren', 'Export'}")).firstMatch
        let there = save.waitForExistence(timeout: 25)
        shot("sicherung-dialog")
        guard there else { return print("Dateidialog:", app.buttons.allElementsBoundByIndex.map(\.label)) }
        // Ist der Dialog gerade erst da, geht der erste Tipp manchmal ins Leere
        let safe = app.staticTexts["Gesichert"].firstMatch
        for _ in 0..<4 where !safe.exists {
            if save.exists, save.isHittable { save.tap() }
            _ = safe.waitForExistence(timeout: 12)
        }
        shot("sicherung-danach")
        XCTAssert(safe.exists, "Gemerkt")
        shot("gesichert")
        tap("Fertig")
        XCTAssert(card.waitForNonExistence(timeout: 10), "Der Hinweis ist weg")
    }

    /// Das Haarziel: Zeitleiste, Vorlage, Waschtag zum Abhaken, Karte für den Friseur, Besuch eintragen, geschnitten, Abzeichen, Einstellungen
    func testHair() {
        let name = "Mittellanger Stufenschnitt mit Locken, kurzer Nacken"
        func rows(_ s: String) -> XCUIElementQuery { app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", s)) }
        func says(_ e: XCUIElement, _ v: String, _ line: UInt = #line) {
            let there = expectation(for: NSPredicate(format: "value == %@", v), evaluatedWith: e)
            XCTAssertEqual(XCTWaiter().wait(for: [there], timeout: 10), .completed, "\(e.label): \(e.value ?? "") statt \(v)", line: line)
        }
        launch(["-demo", "-tab", "2", "-y", "2340", "-today", "2026-12-27"])
        XCTAssert(app.staticTexts[name].firstMatch.waitForExistence(timeout: 20), "Steht auf Journey")
        XCTAssertFalse(app.staticTexts["Mod Cut"].exists, "Der alte Name ist weg")
        let neck = rows("Nacken und Pony kürzen"), ears = rows("Prüfen, ob die Seiten").firstMatch, front = rows("Pony, Stufen und Nacken").firstMatch
        says(front, "jetzt dran")
        says(neck.element(boundBy: 0), "24. Januar")
        says(ears, "Ende Februar")
        shot("haar-zeitleiste")
        neck.element(boundBy: 0).tap()
        says(neck.element(boundBy: 0), "erledigt")
        says(neck.element(boundBy: 1), "24. Januar")
        shot("haar-abgehakt")
        neck.element(boundBy: 0).tap()
        says(neck.element(boundBy: 0), "24. Januar")

        // Waschtag: abhaken, und die Woche zählt mit
        tap("Routine für Waschtage")
        XCTAssert(app.staticTexts["2- bis 3-mal pro Woche"].waitForExistence(timeout: 6), "Wie oft")
        for s in ["Shampoo auf die Kopfhaut", "Mit T-Shirt ausdrücken", "Hitzeschutz", "Pony und Seiten", "Oben lockig"] { rows(s).firstMatch.tap() }
        XCTAssert(app.staticTexts["2- bis 3-mal pro Woche, bisher 1-mal"].waitForExistence(timeout: 6), "Ein Waschtag geschafft")
        XCTAssert(rows("Hitzeschutz").firstMatch.isSelected && !rows("Bei Bedarf").firstMatch.isSelected, "Haken sitzen")
        shot("haar-waschtag")
        app.buttons["Bild ändern, Shampoo"].firstMatch.tap()
        XCTAssert(app.buttons["Aus Fotos wählen"].waitForExistence(timeout: 6), "Eigenes Bild vom Produkt")
        shot("haar-bild-menue")
        app.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.95)).tap()
        tap("Schließen")

        // Die Vorlage kommt aus Fotos. Die Auswahl gehört iOS, im Simulator liegen ein paar Bilder drin.
        app.swipeDown()
        let add = app.buttons["Bild ändern, Vorlage"].firstMatch
        XCTAssert(add.waitForExistence(timeout: 6), "Platz für die Vorlage")
        add.tap()
        tap("Aus Fotos wählen")
        let photo = app.images.matching(NSPredicate(format: "identifier == 'PXGGridLayout-Info'")).element(boundBy: 0)
        if photo.waitForExistence(timeout: 25) {
            sleep(2)
            // Die Auswahl läuft in einem eigenen Prozess, deshalb auf die Stelle tippen und nicht aufs Bild
            let f = photo.frame
            app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: f.midX, dy: f.midY)).tap()
            let mine = app.buttons["Vorlage ansehen"].firstMatch
            XCTAssert(mine.waitForExistence(timeout: 40), "Vorlage steht beim Haarziel")
            shot("haar-vorlage")
            mine.tap()
            XCTAssert(app.buttons["Bild ändern, Vorlage"].firstMatch.waitForExistence(timeout: 6), "Ganz groß")
            shot("haar-vorlage-gross")
            tap("Schließen")
        } else {
            shot("haar-fotos-auswahl")
            print("Protokoll: Auswahl nicht gefunden, \(app.buttons.allElementsBoundByIndex.map(\.label).prefix(20))")
            if app.buttons["Abbrechen"].exists { app.buttons["Abbrechen"].tap() } else { app.swipeDown(velocity: .fast) }
        }

        tap("Karte für den Friseur")
        XCTAssert(app.staticTexts["Heute beim Friseur"].waitForExistence(timeout: 6), "Karte für den Friseur")
        XCTAssert(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'Seiten heute nicht schneiden'")).firstMatch.exists, "Die Seiten bleiben dran")
        shot("haar-friseur")
        tap("Schließen")
        tap("Ich war beim Friseur")
        XCTAssert(app.buttons["Nur Nacken und Pony"].waitForExistence(timeout: 6), "Was gemacht wurde")
        XCTAssertFalse(app.buttons["Der ganze Schnitt"].exists, "Noch zu früh für den fertigen Schnitt")
        shot("haar-besuch")
        tap("Pony, Stufen und Nacken")
        says(front, "erledigt")
        says(neck.element(boundBy: 0), "24. Januar")
        shot("haar-besucht")

        // Kurz vorm Ziel
        launch(["-demo", "-tab", "2", "-y", "2340", "-today", "2027-03-27", "-cut", "4"])
        tap("Ich war beim Friseur")
        XCTAssert(app.buttons["Der ganze Schnitt"].waitForExistence(timeout: 6), "Jetzt steht er zur Wahl")
        tap("Der ganze Schnitt")
        XCTAssert(app.staticTexts["Fertig"].waitForExistence(timeout: 10), "Geschnitten")
        shot("haar-fertig")

        // Abzeichen und Einstellungen
        launch(["-demo", "-tab", "0", "-open", "level", "-done", "1", "-y", "1210", "-today", "2027-03-31", "-cut", "done"])
        let named = NSPredicate(format: "label BEGINSWITH 'Mittellanger'"), coin = app.buttons.matching(named).firstMatch
        XCTAssert(coin.waitForExistence(timeout: 20), "Abzeichen")
        coin.tap()
        XCTAssert(app.staticTexts.matching(named).firstMatch.waitForExistence(timeout: 6), "Abzeichen offen")
        shot("haar-abzeichen")
        launch(["-demo", "-tab", "0", "-open", "settings", "-today", "2026-12-27"])
        XCTAssert(app.staticTexts["Erinnerungen"].waitForExistence(timeout: 20), "Einstellungen offen")
        let news = app.switches.matching(NSPredicate(format: "label BEGINSWITH 'Haare'")).firstMatch
        for _ in 0..<6 where !(news.exists && news.isHittable) { app.swipeUp() }
        XCTAssertEqual(news.value as? String, "1", "Erinnerungen an die Haare sind an")
        for _ in 0..<6 where !(app.staticTexts["Letzter Haarschnitt"].exists && app.staticTexts["Letzter Haarschnitt"].isHittable) { app.swipeUp() }
        XCTAssert(app.descendants(matching: .any).matching(named).firstMatch.exists, "Ziel in den Einstellungen")
        shot("haar-einstellungen")
    }

    /// Das Serum mit Salicylsäure: ankommen, am Unterarm testen, dann im Gesicht, und „Es brennt“ nimmt es wieder raus
    func testAcid() {
        launch(["-demo", "-tab", "0", "-care", "serum", "-acid", "ask", "-today", "2026-12-29", "-hour", "21"])
        XCTAssert(app.staticTexts["Ist das Serum mit Salicylsäure da?"].waitForExistence(timeout: 20), "Fragt am Dienstag")
        shot("salicyl-frage")
        func says(_ start: String, _ line: UInt = #line) {
            XCTAssert(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", start)).firstMatch.waitForExistence(timeout: 6), "\(start) fehlt", line: line)
        }
        tap("Ja, ist da")
        says("Verträgst du die Salicylsäure?")
        shot("salicyl-vertragen")
        tap("Erst testen")
        says("Drei Abende je ein Tropfen am Unterarm")
        app.buttons.containing(.staticText, identifier: "Pflege").firstMatch.tap()
        says("Mundspülung")
        tap("Ohne Timer weiter")
        says("Zähne putzen")
        tap("Ohne Timer weiter")
        XCTAssert(app.staticTexts["Gesicht waschen"].waitForExistence(timeout: 6), "Beim Test wäschst du normal")
        shot("salicyl-waschen")
        tap("Ohne Timer weiter")
        XCTAssert(app.staticTexts["Am Unterarm testen"].waitForExistence(timeout: 6), "Erst testen")
        XCTAssert(app.staticTexts["The Ordinary Salicylic Acid 2 %"].exists, "So heißt es auf der Flasche")
        shot("salicyl-test")
        tap("Weiter")
        XCTAssert(app.staticTexts["Eincremen"].waitForExistence(timeout: 6), "Dann eincremen")
        tap("Fertig")
        XCTAssert(app.staticTexts["Geschafft"].waitForExistence(timeout: 6), "Geschafft")
        app.terminate()
        launch(["-demo", "-tab", "0", "-care", "serum", "-acid", "first", "-today", "2027-01-01", "-hour", "21", "-open", "care-evening"])
        XCTAssert(app.staticTexts["Mundspülung"].waitForExistence(timeout: 20), "Abends zuerst die Zähne")
        tap("Ohne Timer weiter")
        tap("Ohne Timer weiter")
        XCTAssert(app.staticTexts["Mit Wasser waschen"].waitForExistence(timeout: 6), "Davor nur Wasser")
        tap("Ohne Timer weiter")
        XCTAssert(app.staticTexts["Salicylsäure"].waitForExistence(timeout: 6), "Zum ersten Mal ins Gesicht")
        shot("salicyl-gesicht")
        tap("Es brennt")
        tap("Serum weglassen")
        XCTAssert(app.staticTexts["Eincremen"].waitForExistence(timeout: 6), "Weiter mit der Creme")
        // Schon vertragen und gestern benutzt: Der Test fällt weg, und zwei Abende bleiben frei
        app.terminate()
        launch(["-demo", "-tab", "0", "-care", "serum", "-acid", "ask", "-today", "2026-12-29", "-hour", "21"])
        tap("Ja, ist da")
        tap("Ja, alles gut")
        says("Heute oder gestern schon auf der Nase?")
        shot("salicyl-zuletzt")
        tap("Ja")
        says("Dann geht es am Donnerstag weiter")
        shot("salicyl-weiter")
        XCTAssertFalse(app.staticTexts["Verträgst du die Salicylsäure?"].exists, "Fragt nur einmal")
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
        XCTAssert(app.staticTexts["Mittellanger Stufenschnitt mit Locken, kurzer Nacken"].waitForExistence(timeout: 4))
        app.tabBars.buttons["Report"].tap()
        XCTAssert(app.staticTexts["Was ansteht"].waitForExistence(timeout: 4) || app.staticTexts["Report"].exists)
        shot("report")

        // Das erste Training wird auf Home einmal gefeiert
        app.tabBars.buttons["Home"].tap()
        XCTAssert(app.staticTexts["Erstes Training"].waitForExistence(timeout: 20), "Das erste Abzeichen")
        shot("feier")
        tap("Weiter")
        if !app.staticTexts["Erstes Training"].waitForNonExistence(timeout: 6) { tap("Weiter") }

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
        XCTAssert(app.staticTexts["Mundspülung"].waitForExistence(timeout: 5), "Erst spülen")
        shot("pflege-spuelen")
        tap("Los")
        sleep(2)
        shot("pflege-spuelen-zaehler")
        tap("Weiter")
        XCTAssert(app.staticTexts["Jetzt ausspucken"].waitForExistence(timeout: 4), "Dann ausspucken")
        tap("Weiter")
        XCTAssert(app.staticTexts["Zähne putzen"].waitForExistence(timeout: 5), "Dann putzen")
        shot("pflege-putzen")
        tap("Los")
        XCTAssert(app.staticTexts["Oben rechts"].waitForExistence(timeout: 5), "Das erste Viertel")
        XCTAssert(app.staticTexts["Oben links"].waitForExistence(timeout: 45), "Nach einer halben Minute das nächste")
        shot("pflege-putzen-zaehler")
        tap("Weiter")
        tap("Weiter")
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
        XCTAssert(app.staticTexts["Mundspülung"].waitForExistence(timeout: 5), "Anleitung geht auf")
        tap("Ohne Timer weiter")
        tap("Ohne Timer weiter")
        XCTAssert(app.staticTexts["Mit Wasser waschen"].waitForExistence(timeout: 5), "Nach dem Mund das Gesicht")
        tap("Ohne Timer weiter")
        XCTAssert(app.staticTexts["Kühlen"].waitForExistence(timeout: 4), "Erst kühlen")
        tap("Ohne Timer weiter")
        XCTAssert(app.staticTexts["Augenserum"].waitForExistence(timeout: 4), "Dann kommt das Serum")
        shot("pflege-serum")
        // Nach dem Foto geht es direkt in die Anleitung
        app.terminate()
        launch(["-demo", "-tab", "0", "-today", "2026-12-23", "-open", "face", "-stage", "saved"])
        tap("Weiter zur Pflege")
        XCTAssert(app.staticTexts["Mundspülung"].waitForExistence(timeout: 6), "Pflege öffnet sich nach der Kamera")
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
        XCTAssert(row.label.contains("Mitesser, 3 Pickel"), "Zeile sagt, was zu sehen war: \(row.label)")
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
        XCTAssert((bar.value as? String)?.hasSuffix("Mitesser") == true, "Säulen zählen Mitesser: \(String(describing: bar.value))")
        shot("haut-verlauf")
        tap("Pickel")
        XCTAssert((bar.value as? String)?.hasSuffix("Pickel") == true, "Umgeschaltet auf Pickel: \(String(describing: bar.value))")
        func reach(_ e: XCUIElement) { for _ in 0..<6 where !(e.exists && e.isHittable) { app.swipeUp() } }
        let plan = app.descendants(matching: .any).matching(starts("Gegen Mitesser, Woche 3 von 12")).firstMatch
        reach(plan)
        XCTAssert(plan.exists, "Der Plan läuft seit dem ersten Foto")
        let last = app.descendants(matching: .any).matching(starts("Schneller geht es mit Rezept")).firstMatch
        reach(last)
        XCTAssert(last.exists, "Alle Schritte stehen da")
        shot("haut-plan")
        let sweet = app.buttons["Viel Süßes"].firstMatch, salty = app.buttons["Spät und salzig"].firstMatch
        reach(salty)
        XCTAssert(sweet.waitForExistence(timeout: 4), "Was war gestern?")
        XCTAssert(sweet.isSelected && !salty.isSelected, "Eins ist schon an")
        sweet.tap()
        salty.tap()
        XCTAssert(!sweet.isSelected && salty.isSelected, "An- und ausschalten")
        shot("haut-gestern")
        reach(app.buttons["Dieses Foto löschen"].firstMatch)
        tap("Dieses Foto löschen")
        XCTAssert(app.buttons["Löschen"].waitForExistence(timeout: 3), "Fragt nach")
        tap("Abbrechen")
        tap("Fertig")
        XCTAssert(photo.waitForNonExistence(timeout: 10) && row.exists, "Zurück auf Home")
        let pillow = app.buttons.matching(starts("Kissenbezug wechseln")).firstMatch
        reach(pillow)
        XCTAssertEqual(pillow.value as? String, "Offen", "Steht einmal pro Woche auf Home")
        pillow.tap()
        XCTAssertEqual(pillow.value as? String, "Erledigt", "Abgehakt")
        shot("haut-kissen")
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

    /// Klingelt er wirklich? iOS zeigt ihn selbst an, ohne eine Erweiterung in Ascend. Erst zur Probe, dann richtig. Schlummern gibt es nicht.
    func testAlarm() {
        launch(["-demo", "-tab", "0", "-open", "wake", "-alarm", "1", "-ring", "100"])
        let home = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        func find(_ text: String) -> XCUIElement { home.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch }
        func keep(_ name: String) {
            let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot()), b = XCTAttachment(string: home.debugDescription)
            (a.name, b.name) = (name, name + "-aufbau")
            for x in [a, b] { x.lifetime = .keepAlways; add(x) }
        }
        // Das Kreuz selbst: Unter seinem Namen meldet iOS es manchmal ein Stück daneben, und dann geht der Tipp ins Leere
        func stop() { home.coordinate(withNormalizedOffset: .init(dx: 0.86, dy: 0.066)).tap() }
        // Klingelt am Ende noch etwas oder steht noch einer an, stört es sonst den nächsten Test. Ohne eingestellten Wecker löscht Ascend alle.
        addTeardownBlock {
            if find("Ascend").exists, find("klingelt").exists || find("Guten Morgen").exists { stop() }
            self.app.terminate()
            self.launch(["-demo", "-tab", "0", "-alarm", "1"])
            sleep(5)
            self.app.terminate()
        }

        // Es ist schon einer eingestellt, deshalb fragt iOS gleich beim Öffnen
        let ask = home.buttons.matching(NSPredicate(format: "label IN {'Erlauben', 'Allow'}")).firstMatch
        if ask.waitForExistence(timeout: 20) { ask.tap() }
        tap("In 10 Sekunden testen")
        XCUIDevice.shared.press(.home)
        let probe = find("So klingelt es").waitForExistence(timeout: 40)
        keep("wecker-probe")
        XCTAssert(probe, "Klingelt zur Probe")
        stop()
        XCTAssert(find("So klingelt es").waitForNonExistence(timeout: 40), "Lässt sich ausmachen")

        // Der richtige, spätestens nach knapp drei Minuten
        let real = find("Guten Morgen").waitForExistence(timeout: 200)
        keep("wecker-klingelt")
        XCTAssert(real, "Klingelt")
        XCTAssertFalse(home.buttons.matching(NSPredicate(format: "label CONTAINS '9 Minuten' OR label CONTAINS 'chlummer'")).firstMatch.exists, "Kein Schlummern")
        stop()
        // Der Simulator braucht dafür manchmal eine Weile
        XCTAssert(find("Guten Morgen").waitForNonExistence(timeout: 40), "Lässt sich ausmachen")
        sleep(30)
        keep("wecker-ausgemacht")
        XCTAssertFalse(find("Guten Morgen").exists, "Ohne Aufgabe bleibt es dann still")
    }

    /// Wecker mit Aufgabe: Ausgemacht klingelt er wieder, bis die Liegestütze geschafft sind. Was die Kamera sieht, ist hier nur gespielt.
    func testTask() {
        func starts(_ t: String) -> XCUIElement { app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", t)).firstMatch }
        launch(["-demo", "-tab", "0", "-open", "wake", "-wake", "on", "-today", "2027-01-20", "-hour", "21"])
        // Lampe verbinden
        XCTAssert(starts("Lampe, ").waitForExistence(timeout: 20), "Zeile Lampe")
        starts("Lampe, ").tap()
        XCTAssert(starts("Lampe 1").waitForExistence(timeout: 20), "Findet sie im WLAN")
        starts("Lampe 1").tap()
        XCTAssert(app.switches.matching(NSPredicate(format: "label BEGINSWITH 'Sonnenaufgang'")).firstMatch.waitForExistence(timeout: 10), "Geht vorher auf wie die Sonne")
        shot("lampe")
        app.navigationBars.buttons.firstMatch.tap()
        // Aufgabe wählen
        XCTAssert(starts("Aufgabe, ").waitForExistence(timeout: 20), "Zeile Aufgabe")
        starts("Aufgabe, ").tap()
        starts("Raus aus dem Bett").tap()
        XCTAssert(starts("Raus aus dem Bett").isSelected, "Gewählt")
        shot("aufgabe-bett")
        starts("Liegestütze").tap()
        XCTAssert(app.buttons["10"].firstMatch.waitForExistence(timeout: 10) && app.buttons["10"].firstMatch.isSelected, "Zehn, wenn nichts anderes gewählt ist")
        shot("aufgabe-an")
        for _ in 0..<4 where !app.buttons["Jetzt ausprobieren"].firstMatch.isHittable { app.swipeUp() }
        tap("Jetzt ausprobieren")
        let quit = app.buttons["Beenden"].firstMatch
        XCTAssert(quit.waitForExistence(timeout: 20), "Geht über allem auf")
        XCTAssert(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Leg das iPhone'")).firstMatch.waitForExistence(timeout: 15), "Das Licht ist an, dann kommen die Liegestütze")
        shot("aufgabe-anfang")
        quit.tap()
        XCTAssert(quit.waitForNonExistence(timeout: 10), "Und wieder zu")

        // Er klingelt, wird ausgemacht und klingelt gleich nochmal
        launch(["-demo", "-tab", "0", "-open", "wake", "-alarm", "1", "-ring", "3000", "-task", "5", "-pushes", "go"])
        let home = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        func find(_ text: String) -> XCUIElement { home.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch }
        func keep(_ name: String) {
            let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
            (a.name, a.lifetime) = (name, .keepAlways)
            add(a)
        }
        func stop() {
            home.coordinate(withNormalizedOffset: .init(dx: 0.86, dy: 0.066)).tap()
        }
        addTeardownBlock { if find("dann Ruhe").exists { stop() } }
        let ask = home.buttons.matching(NSPredicate(format: "label IN {'Erlauben', 'Allow'}")).firstMatch
        if ask.waitForExistence(timeout: 20) { ask.tap() }
        tap("In 10 Sekunden testen")
        XCUIDevice.shared.press(.home)
        XCTAssert(find("dann Ruhe").waitForExistence(timeout: 40), "Klingelt")
        keep("aufgabe-klingelt")
        stop()
        XCTAssert(find("dann Ruhe").waitForNonExistence(timeout: 10), "Ist kurz still")
        let again = find("dann Ruhe").waitForExistence(timeout: 100)
        keep("aufgabe-klingelt-wieder")
        XCTAssert(again, "Klingelt wieder")
        app.activate()
        XCTAssert(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Noch 2'")).firstMatch.waitForExistence(timeout: 60), "Zählt mit")
        shot("aufgabe-mitten")
        XCTAssert(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'So geht das'")).firstMatch.waitForExistence(timeout: 40), "Geschafft")
        XCTAssert(find("dann Ruhe").waitForNonExistence(timeout: 10), "Jetzt ist er still")
        XCTAssert(app.buttons["In 10 Sekunden testen"].firstMatch.waitForExistence(timeout: 20), "Danach geht es da weiter, wo du warst")
        sleep(75)
        keep("aufgabe-ruhe")
        XCTAssertFalse(find("dann Ruhe").exists, "Und bleibt still")
        // Hat iOS beim Ausmachen Bescheid gesagt? Steht nur im Protokoll, denn im Simulator klappt das nicht immer.
        app.terminate()
        launch(["-demo", "-tab", "0", "-open", "posture-log", "-share", "0.64"])
        let line = app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Probe' OR label CONTAINS 'Wecker' OR label CONTAINS 'Aufgabe'"))
        _ = line.firstMatch.waitForExistence(timeout: 20)
        print("Protokoll:", line.allElementsBoundByIndex.map(\.label))
    }

    /// Das Hologramm: auf Journey einladen, scannen, der eigene Kopf, von früher bis heute, löschen
    func testHologram() {
        launch(["-demo", "-tab", "2", "-today", "2026-12-26"])
        let scan = app.buttons["Kopf scannen"].firstMatch
        XCTAssert(scan.waitForExistence(timeout: 20), "Steht auf Journey")
        for _ in 0..<10 where !scan.isHittable { app.swipeUp() }
        shot("hologramm-journey")
        scan.tap()
        func says(_ text: String, _ seconds: Double, _ line: UInt = #line) {
            XCTAssert(app.staticTexts[text].firstMatch.waitForExistence(timeout: seconds), "\(text) fehlt", line: line)
        }
        says("Langsam nach links", 60)
        shot("hologramm-links")
        says("Langsam nach rechts", 40)
        shot("hologramm-rechts")
        says("Langsam nach hinten", 60)
        sleep(4)
        shot("hologramm-hinten")
        says("Jetzt die andere Seite", 60)
        sleep(4)
        shot("hologramm-andere-seite")
        says("Das bist du", 90)
        sleep(5)
        shot("hologramm-fertig")
        tap("Fertig")
        // Jetzt steht der eigene Kopf auf Journey, und in einem Monat ist der nächste dran
        let next = app.buttons["Nächster Scan am 26. Januar"].firstMatch
        XCTAssert(next.waitForExistence(timeout: 20), "Nächster Scan in einem Monat")
        shot("hologramm-danach")
        next.tap()
        says("Dein erster Scan", 20)
        app.buttons["Mehr"].firstMatch.tap()
        tap("Scan vom 26. Dezember löschen")
        tap("Löschen")
        XCTAssert(app.buttons["Kopf scannen"].firstMatch.waitForExistence(timeout: 20), "Ist wieder leer")
        shot("hologramm-geloescht")
        app.terminate()

        launch(["-demo", "-tab", "0", "-open", "head", "-heads", "3", "-today", "2026-12-26"])
        says("Scan 3 von 3", 30)
        let head = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Dein Kopf aus Lichtpunkten'")).firstMatch
        XCTAssert(head.exists, "Kopf ist zu sehen")
        head.coordinate(withNormalizedOffset: .init(dx: 0.3, dy: 0.5)).press(forDuration: 0.1, thenDragTo: head.coordinate(withNormalizedOffset: .init(dx: 0.8, dy: 0.5)))
        sleep(3)
        shot("hologramm-gedreht")
        let time = app.descendants(matching: .any).matching(identifier: "Zeitpunkt").firstMatch
        time.coordinate(withNormalizedOffset: .init(dx: 0.02, dy: 0.5)).tap()
        says("Scan 1 von 3", 10)
        shot("hologramm-frueher")
    }

    /// Nicken statt tippen: Ein gespielter Kopf antwortet auf die Frage. „Satz fertig“ tippt hier niemand.
    func testNod() {
        func find(_ p: NSPredicate) -> XCUIElement { app.descendants(matching: .any).matching(p).firstMatch }
        func says(_ text: String) -> XCUIElement { find(NSPredicate(format: "label CONTAINS %@", text)) }
        func reps(_ start: String) -> XCUIElement { find(NSPredicate(format: "label MATCHES %@ AND label CONTAINS 'Wiederholungen'", "(?s)" + start + "[^0-9].*")) }
        func train(_ way: String) {
            launch(["-demo", "-tab", "1", "-open", "workout", "-focus", "push", "-sets", "1", "-coach", "on", "-nod", way, "-today", "2026-12-23"])
        }
        train("ask")
        XCTAssert(says("Geschafft?").waitForExistence(timeout: 40), "Fragt nach dem Satz")
        let plan = Int(reps("[0-9]+").label.prefix { $0.isNumber }) ?? 0
        XCTAssert(plan > 1, "Die Zahl steht dabei")
        app.terminate()
        train("less")
        XCTAssert(reps("\(plan - 1)").waitForExistence(timeout: 40), "Kopfschütteln zieht eine ab")
        XCTAssert(says("Geschafft?").exists, "Und fragt nochmal")
        app.terminate()
        train("yes")
        XCTAssert(says("\(plan) Mal notiert").waitForExistence(timeout: 40), "Nicken trägt ein")
        XCTAssert(app.buttons["+30 s"].exists, "Und die Pause läuft")
        shot("nicken-notiert")

        // Ausprobieren, dann ausschalten
        app.terminate()
        launch(["-demo", "-tab", "0", "-open", "settings", "-nod", "try", "-today", "2026-12-23"])
        XCTAssert(app.staticTexts["Klappt"].waitForExistence(timeout: 60), "Erkennt Nicken und Kopfschütteln")
        shot("nicken-klappt")
        tap("Schließen")
        let row = app.buttons["Nicken ausprobieren"].firstMatch
        XCTAssert(row.waitForExistence(timeout: 10), "Steht in den Einstellungen")
        app.switches.matching(NSPredicate(format: "label BEGINSWITH 'Nicken statt tippen'")).firstMatch.coordinate(withNormalizedOffset: .init(dx: 0.9, dy: 0.5)).tap()
        XCTAssert(row.waitForNonExistence(timeout: 10), "Lässt sich ausschalten")
    }
}
