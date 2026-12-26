import AlarmKit
import Foundation
import UIKit
import UserNotifications

/// Spielt Abende und Morgen mit dem Wecker durch: ausmachen, wieder klingeln, Liegestütze, auslassen. Die Uhr läuft in Sprüngen.
let center = UNUserNotificationCenter.current(), clock = AlarmManager.shared

var bad = 0, good = 0
@MainActor func check(_ ok: Bool, _ what: @autoclosure () -> String, line: Int = #line) { if ok { good += 1 } else { bad += 1; print("    FEHLER Zeile \(line): \(what())") } }
typealias SetClock = @convention(c) (Int64) -> Void
typealias GetClock = @convention(c) () -> Int64
let setClock = unsafeBitCast(dlsym(nil, "zeit_set")!, to: SetClock.self), getClock = unsafeBitCast(dlsym(nil, "zeit_get")!, to: GetClock.self)
func jump(_ minutes: Double) { setClock(getClock() + Int64((minutes * 60).rounded())) }
func go(to d: Date) { setClock(getClock() + Int64(d.timeIntervalSinceNow.rounded(.up))) }

@MainActor func run() async {
  let store = AppStore.shared, w = AlarmService.shared
  UIApplication.shared.applicationState = .active
  /// Was noch kommt, in Minuten ab jetzt, nur bis zum Mittag
  func soon() -> [Int] {
    let left: [Double] = clock.items.values.map { $0.at.timeIntervalSinceNow }.filter { $0 > 0 && $0 < 21600 }
    return left.sorted().map { Int(($0 / 60).rounded()) }
  }
  func titles() -> [String] { clock.loud.map(\.item.title) }
  @MainActor func settle() async { w.sync(); await w.settled(); try? await Task.sleep(for: .milliseconds(30)) }
  /// Morgen früh um halb sieben, mit Aufgabe
  @MainActor func evening(_ goal: Int? = 10) async -> Date {
    let day = Day(Date()) + 1
    go(to: Bedtime.date(22, Day(Date())))
    store.refreshDay()
    store.update { d in d.settings.wake = Wake(work: true, free: true, once: nil, task: goal); d.settings.wakeWork = 6.5; d.settings.wakeFree = 6.5; d.settings.morningReminder = true; d.up = nil; d.tasked = nil }
    await settle()
    return Bedtime.date(6.5, day)
  }
  /// Ascend geht auf
  @MainActor func open() async { UIApplication.shared.applicationState = .active; store.refreshDay(); w.check(); await settle(); w.check() }
  @MainActor func away() { UIApplication.shared.applicationState = .background; store.refreshDay() }
  Notifier.listen()
  if !store.loaded { store.refreshDay() }
  check(store.loaded, "Daten sind da")

  print("1. Abends einstellen")
  var at = await evening()
  check(clock.items.count == 8 && w.rings.count == 7, "Sieben Morgen und eine Reserve: \(clock.items.count), \(w.rings.count)")
  let n = clock.changes
  await settle(); await settle()
  check(clock.changes == n, "Steht alles, fasst der Abgleich nichts mehr an")
  check(clock.items.values.filter { $0.title == "Guten Morgen" && $0.second == "Liegestütze" }.count == 7, "Statt Weiterschlafen steht die Aufgabe auf dem Wecker")

  print("2. Ausmachen reicht nicht")
  away(); go(to: at); jump(0.1)
  check(titles() == ["Guten Morgen"], "Klingelt: \(titles())")
  let cards = center.seen.count
  await clock.press()
  check(clock.loud.isEmpty && soon() == [3], "Drei Minuten Ruhe, die Reserve ist weg: \(soon())")
  check(center.seen.count == cards + 1 && center.seen.last?.title == "10 Liegestütze, dann ist Ruhe", "Sagt, was zu tun ist: \(center.seen.last?.title ?? "")")
  await store.tell()
  check(store.data.up == nil && center.seen.count == cards + 1, "Der Morgen fängt noch nicht an")
  jump(3.1)
  check(titles() == ["Erst Liegestütze, dann Ruhe"], "Klingelt wieder: \(titles())")
  await clock.press()
  check(soon() == [3], "Und nochmal: \(soon())")

  print("3. Liegestütze machen")
  jump(1)
  await open()
  check(w.duty?.goal == 10 && w.duty?.kind == .real && w.duty?.since == at, "Geht beim Öffnen von allein auf: \(String(describing: w.duty))")
  await w.hold()
  check(soon() == [5], "Solange du dabei bist, ist es still: \(soon())")
  // Eingeschlafen
  jump(5.1)
  check(titles().count == 1, "Nichts gemacht: Es klingelt wieder")
  await w.hold()
  check(clock.loud.isEmpty && soon() == [5], "Mit dem Weitermachen ist es wieder still: \(soon())")
  await w.finish()
  check(soon().isEmpty && clock.loud.isEmpty && store.data.tasked == Day(Date()), "Geschafft, nichts klingelt mehr: \(soon())")
  check(w.duty != nil, "Noch zu sehen, bis das Licht ausgeht")
  w.close()
  check(w.duty == nil && store.data.up?.day == Day(Date()), "Wach")
  await settle()
  check(clock.items.count == 8, "Morgen steht schon alles bereit: \(clock.items.count)")
  jump(8); await open()
  check(w.duty == nil && clock.loud.isEmpty, "Und bleibt heute still")

  print("4. Der zweite Knopf führt direkt hin")
  at = await evening()
  away(); go(to: at); jump(0.1)
  await clock.press(second: true)
  check(clock.loud.isEmpty && w.duty?.kind == .real && soon() == [5], "Still, offen, und falls du einschläfst, klingelt es: \(soon())")
  await w.finish(); w.close(); await settle()
  check(soon().isEmpty, "Fertig")

  print("5. iOS sagt nicht Bescheid")
  clock.tells = false
  at = await evening()
  away(); go(to: at); jump(0.2)
  await clock.press()
  check(clock.loud.isEmpty && soon() == [5], "Die Reserve bleibt: \(soon())")
  jump(5)
  check(titles().count == 1, "Klingelt nach fünf Minuten")
  await clock.press()
  // Irgendetwas weckt Ascend im Hintergrund: Dann rückt es nach
  jump(1); await settle()
  check(soon() == [3], "Rückt nach: \(soon())")
  await open(); await w.finish(); w.close()
  at = await evening()
  check(clock.items.count == 10, "Ab jetzt stehen drei bereit: \(clock.items.count)")
  away(); go(to: at); jump(0.1); await clock.press()
  check(soon() == [5, 10, 15], "Auch ohne jede Hilfe: \(soon())")
  clock.tells = true
  jump(5); await clock.press()
  check(soon() == [3], "Meldet sich iOS doch, reicht wieder eins: \(soon())")
  await open(); await w.finish(); w.close()
  at = await evening()
  check(clock.items.count == 8, "Und die Reserve ist wieder klein: \(clock.items.count)")

  print("6. Heute nicht, und wenn gar nichts passiert")
  away(); go(to: at); jump(0.1); await clock.press(); await open()
  await w.finish(skipped: true); w.close(); await settle()
  check(soon().isEmpty && store.data.tasked == Day(Date()), "Ausgelassen")
  at = await evening()
  away(); go(to: at); jump(0.1); await clock.press(); jump(3.1); await clock.press()
  check(w.duty != nil, "Offen")
  jump(43)
  let left = soon()
  await clock.press(); await open()
  check(w.duty == nil && soon().isEmpty, "Nach einer Dreiviertelstunde ist Schluss: \(left) \(soon())")
  await store.tell(rose: true)
  check(store.data.up?.day == Day(Date()), "Dann fängt der Morgen so an")

  print("7. Schon vorher wach")
  at = await evening()
  go(to: at); jump(-60); await open()
  let u = Wake.early(store.data, now: Date())
  check(u?.kind == .early && w.duty == nil, "Eine Stunde vorher angeboten")
  if let u { w.start(u) }
  w.check()
  check(w.duty?.kind == .early, "Bleibt offen")
  w.close(); await settle()
  check(w.duty == nil && soon() == [60, 65], "Doch später: Er klingelt wie geplant: \(soon())")
  if let u { w.start(u) }
  await w.finish(); w.close(); await settle()
  check(soon().isEmpty && Wake.next(store.data, now: Date())?.day == Day(Date()) + 1, "Gemacht: Heute klingelt nichts mehr: \(soon())")
  go(to: at); jump(1); await open()
  check(w.duty == nil && clock.loud.isEmpty, "Auch nicht zur Weckzeit")

  print("8. Ausprobieren")
  _ = await evening()
  UserDefaults.standard.removeObject(forKey: "wakeHeard")
  var ok = await w.test(after: 10)
  check(ok && clock.items.values.filter { $0.title.hasPrefix("Erst Liegestütze") }.count == 3, "Probe und Reserve")
  jump(0.2)
  check(titles().count == 1, "Klingelt zur Probe")
  await clock.press()
  check(soon().contains(1) && w.duty?.kind == .drill, "Eine Minute später wieder: \(soon())")
  jump(1.1)
  check(titles().count == 1, "Klingelt nochmal")
  await open(); await w.hold()
  check(clock.loud.isEmpty && w.duty?.kind == .drill, "Aufgabe offen")
  await w.finish(); w.close(); await settle()
  check(clock.items.count == 8 && store.data.tasked == nil && store.data.up == nil && w.duty == nil, "Danach ist alles wie vorher: \(clock.items.count)")
  w.start(Wake.Duty(goal: 5, since: Date(), kind: .drill)); await w.hold(); w.check()
  check(w.duty?.kind == .drill && clock.items.count == 8, "Nur die Liegestütze: ohne Klingeln")
  await w.finish(skipped: true); w.close()
  check(w.duty == nil && store.data.tasked == nil, "Und zu")

  print("9. Ohne Aufgabe alles wie vorher")
  at = await evening(nil)
  check(clock.items.count == 7 && clock.items.values.allSatisfy { $0.second == "Noch 9 Minuten" }, "Sieben normale Wecker: \(clock.items.count)")
  away(); go(to: at); jump(0.1)
  await clock.press(second: true)
  check(clock.loud.isEmpty && soon() == [9], "Noch neun Minuten: \(soon())")
  jump(9.1); await clock.press()
  check(store.data.up?.day == Day(Date()) && w.duty == nil && soon().isEmpty, "Aus heißt wach")
  ok = await w.test(after: 10)
  jump(0.2)
  check(ok && titles() == ["So klingelt es"], "Probe: \(titles())")
  await clock.press()
  check(clock.items.values.allSatisfy { $0.title == "Guten Morgen" }, "Einmal reicht")

  print("10. Knifflige Momente")
  at = await evening()
  // Genau zur Weckzeit gleicht Ascend ab, bevor iOS so weit ist
  clock.lag = 1.5
  go(to: at)
  await settle()
  clock.lag = 0
  check(titles() == ["Guten Morgen"], "Der Abgleich nimmt nichts weg, was gerade losgeht: \(titles())")
  // iOS nimmt nichts mehr an: Dann bleibt die Reserve stehen
  clock.room = 0
  await clock.press()
  check(soon() == [5], "Lieber die Reserve als gar nichts: \(soon())")
  clock.room = 60
  await open(); await w.finish(); w.close()
  // Aufgabe geändert, solange alles schon steht
  _ = await evening()
  store.update { $0.settings.wake?.task = nil }; await settle()
  check(clock.items.count == 7 && clock.items.values.allSatisfy { $0.second == "Noch 9 Minuten" }, "Aus: normale Wecker")
  store.update { $0.settings.wake?.task = 15 }; await settle()
  check(clock.items.count == 8 && clock.items.values.filter { $0.second == "Liegestütze" }.count == 8, "An: mit Aufgabe")
  // Eine halbe Minute vorher verschoben
  at = await evening(nil)
  go(to: at); jump(-0.5); await open()
  store.update { $0.settings.wake?.once = .init(day: Day(Date()), hour: 7) }; await settle()
  jump(1)
  check(clock.loud.isEmpty && soon() == [29], "Zur alten Zeit bleibt es still: \(titles()) \(soon())")
  jump(30)
  check(titles() == ["Guten Morgen"], "Zur neuen klingelt er: \(titles())")
  await clock.press()
  // Eine halbe Minute vorher ausgeschaltet
  at = await evening(nil)
  go(to: at); jump(-0.5); await open()
  store.update { $0.settings.wake = nil }; await settle()
  jump(1)
  check(clock.loud.isEmpty && clock.items.isEmpty, "Aus ist aus, auch kurz vorher: \(titles()) \(clock.items.count)")
}

Task { @MainActor in
  await run()
  print(bad == 0 ? "OK, \(good) Prüfungen" : "\(bad) Fehler, \(good) ok")
  exit(bad == 0 ? 0 : 1)
}
RunLoop.main.run()
