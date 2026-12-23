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
        XCTAssert(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Satz 3 von 4'")).firstMatch.waitForExistence(timeout: 4), "Macht bei Satz 3 weiter")
        for _ in 0..<40 {
            if app.staticTexts["Geschafft"].exists { break }
            if app.buttons["Weiter"].exists { app.buttons["Weiter"].tap() }
            else if app.buttons["Satz fertig"].exists { app.buttons["Satz fertig"].tap() }
            else if app.buttons["Los"].exists { app.buttons["Los"].tap(); tap("Stopp") }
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

        // Fitbit von Hand
        app.tabBars.buttons["Home"].tap()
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
        launch(["-demo", "-tab", "0", "-night", "none"])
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

    func testCompareSlider() {
        launch(["-demo", "-tab", "2"])
        let c = app.otherElements.matching(NSPredicate(format: "label BEGINSWITH 'Vergleich'")).firstMatch
        XCTAssert(c.waitForExistence(timeout: 6), "Vergleich ist da")
        c.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.5)).press(forDuration: 0.1, thenDragTo: c.coordinate(withNormalizedOffset: .init(dx: 0.15, dy: 0.5)))
        shot("slider")
        tap("Altes Foto")
        tap("Spiegeln")
        sleep(1)
        XCTAssert(c.exists, "Vergleich steht nach dem Spiegeln noch da")
        shot("gespiegelt")
        tap("Zeitraffer")
        tap("Als Video")
        XCTAssert(app.buttons["Video sichern"].waitForExistence(timeout: 30), "Zeitraffer wird zum Video")
    }
}
