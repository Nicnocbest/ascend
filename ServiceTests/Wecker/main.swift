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

let store = AppStore.shared, w = AlarmService.shared
/// Was noch kommt, in Minuten ab jetzt, nur bis zum Mittag
@MainActor func soon() -> [Int] {
  let left: [Double] = clock.items.values.map { $0.at.timeIntervalSinceNow }.filter { $0 > 0 && $0 < 21600 }
  return left.sorted().map { Int(($0 / 60).rounded()) }
}
/// Sekunden bis zum nächsten Klingeln
@MainActor func gap() -> Int { Int((clock.items.values.map { $0.at.timeIntervalSinceNow }.filter { $0 > 0 }.min() ?? -1).rounded()) }
@MainActor func titles() -> [String] { clock.loud.map(\.item.title) }
@MainActor func pause(_ seconds: Double = 0.06) async { try? await Task.sleep(for: .seconds(seconds)) }
@MainActor func settle() async { w.sync(); await w.settled(); await pause(0.03) }
/// Morgen früh um halb sieben
@MainActor func evening(_ job: Wake.Job? = .push) async -> Date {
  let day = Day(Date()) + 1
  go(to: Bedtime.date(22, Day(Date())))
  store.refreshDay()
  store.update { d in d.settings.wake = Wake(work: true, free: true, job: job, goal: job == .push ? 10 : nil); d.settings.wakeWork = 6.5; d.settings.wakeFree = 6.5; d.settings.morningReminder = true; d.up = nil; d.tasked = nil }
  await settle()
  return Bedtime.date(6.5, day)
}
/// Ascend geht auf
@MainActor func open() async { UIApplication.shared.applicationState = .active; store.refreshDay(); w.check(); await settle(); w.check() }
@MainActor func away() { UIApplication.shared.applicationState = .background; store.refreshDay() }
/// So kurz nach dem Ausmachen klingelt es wieder
@MainActor func quick() -> Bool { (18...20).contains(gap()) }
/// So lange bleibt es still, wenn du dabei bist
@MainActor func calm() -> Bool { (73...75).contains(gap()) }
/// Läuft Ascend im Hintergrund, bekommt es jedes Klingeln mit
@MainActor var alive: Task<Void, Never>?
@MainActor func live(_ on: Bool) { alive?.cancel(); alive = on ? Task { await w.follow() } : nil }

@MainActor func run() async {
  UIApplication.shared.applicationState = .active
  Notifier.listen()
  if !store.loaded { store.refreshDay() }
  check(store.loaded, "Daten sind da")
  live(true)

  print("1. Abends einstellen")
  var at = await evening()
  check(clock.items.count == 8 && w.rings.count == 7, "Sieben Morgen und eine Reserve: \(clock.items.count), \(w.rings.count)")
  let n = clock.changes
  await settle(); await settle()
  check(clock.changes == n, "Steht alles, fasst der Abgleich nichts mehr an")
  check(clock.items.values.filter { $0.title == "Guten Morgen" && $0.second == "Liegestütze" }.count == 7, "Auf dem Wecker steht die Aufgabe, kein Schlummern")

  print("2. Ausmachen reicht nicht")
  away(); go(to: at); jump(0.1); await pause()
  check(titles() == ["Guten Morgen"], "Klingelt: \(titles())")
  let cards = center.seen.count
  await clock.press(); await pause()
  check(clock.loud.isEmpty && quick() && soon() == [0], "Zwanzig Sekunden Ruhe, die Reserve ist weg: \(gap()) \(soon())")
  check(center.seen.count == cards + 1 && center.seen.last?.title == "10 Liegestütze, dann ist Ruhe", "Sagt, was zu tun ist: \(center.seen.last?.title ?? "")")
  await store.tell()
  check(store.data.up == nil && center.seen.count == cards + 1, "Der Morgen fängt noch nicht an")
  for _ in 0..<3 {
    jump(0.4); await pause()
    check(titles() == ["Erst Liegestütze, dann Ruhe"], "Klingelt wieder: \(titles())")
    await clock.press(); await pause()
    check(clock.loud.isEmpty && quick(), "Und nochmal: \(gap())")
  }

  print("3. Liegestütze machen")
  jump(1); await pause()
  await open()
  check(w.duty?.steps == [.push(10)] && w.duty?.kind == .real && w.duty?.since == at, "Geht beim Öffnen von allein auf: \(String(describing: w.duty))")
  await w.hold(); await pause()
  check(clock.loud.isEmpty && calm(), "Solange du dabei bist, ist es still: \(gap())")
  // Eingeschlafen
  jump(1.4); await pause()
  check(titles().count == 1, "Nichts gemacht: Es klingelt wieder")
  await w.hold(); await pause(1.8)
  check(clock.loud.isEmpty && calm(), "Mit dem Weitermachen ist es wieder still, und dabei bleibt es: \(gap())")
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
  away(); go(to: at); jump(0.1); await pause()
  await clock.press(second: true); await pause(1.8)
  check(clock.loud.isEmpty && w.duty?.kind == .real && calm(), "Still, offen, und falls du einschläfst, klingelt es: \(gap())")
  await w.finish(); w.close(); await settle()
  check(soon().isEmpty, "Fertig")

  print("5. iOS sagt nicht Bescheid")
  clock.tells = false
  at = await evening()
  away(); go(to: at); jump(0.1); await pause()
  await clock.press(); await pause(1.8)
  check(clock.loud.isEmpty && quick(), "Ascend merkt es selbst: \(gap())")
  await open(); await w.finish(); w.close()
  // Ascend läuft auch nicht im Hintergrund
  UserDefaults.standard.removeObject(forKey: "wakeHeard")
  live(false)
  at = await evening()
  away(); go(to: at); jump(0.2)
  await clock.press()
  check(clock.loud.isEmpty && soon() == [5], "Dann bleibt die Reserve: \(soon())")
  jump(5)
  check(titles().count == 1, "Klingelt nach fünf Minuten")
  await clock.press()
  // Irgendetwas weckt Ascend im Hintergrund: Dann rückt es nach
  jump(1); await settle()
  check(quick(), "Rückt nach: \(gap())")
  await open(); await w.finish(); w.close()
  at = await evening()
  check(clock.items.count == 17, "Ab jetzt stehen zehn bereit: \(clock.items.count)")
  away(); go(to: at); jump(0.1); await clock.press()
  check(soon().prefix(4) == [2, 4, 6, 8] && soon().last == 30, "Auch ohne jede Hilfe: \(soon())")
  clock.tells = true
  live(true); await pause()
  jump(2); await pause()
  await clock.press(); await pause()
  check(quick() && soon() == [0], "Meldet sich iOS doch, reicht wieder eins: \(soon())")
  await open(); await w.finish(); w.close()
  at = await evening()
  check(clock.items.count == 8, "Und die Reserve ist wieder klein: \(clock.items.count)")

  print("6. Heute nicht, und wenn gar nichts passiert")
  away(); go(to: at); jump(0.1); await pause(); await clock.press(); await open()
  await w.finish(skipped: true); w.close(); await settle()
  check(soon().isEmpty && store.data.tasked == Day(Date()), "Ausgelassen")
  at = await evening()
  away(); go(to: at); jump(0.1); await pause(); await clock.press(); jump(0.4); await pause(); await clock.press(); await pause()
  check(w.duty != nil, "Offen")
  jump(45.5); await pause()
  await clock.press(); await open()
  check(w.duty == nil && soon().isEmpty, "Nach einer Dreiviertelstunde ist Schluss: \(soon())")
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
  _ = await evening(.bed)
  UserDefaults.standard.removeObject(forKey: "wakeHeard")
  var ok = await w.test(after: 10)
  check(ok && clock.items.values.filter { $0.title == "Raus aus dem Bett" && $0.second == "Hose scannen" }.count == 3, "Probe und Reserve: \(clock.items.values.map { "\($0.title) \($0.second ?? "")" })")
  jump(0.2); await pause()
  check(titles().count == 1, "Klingelt zur Probe")
  await clock.press(); await pause()
  check(quick() && w.duty?.kind == .drill && w.duty?.steps == [.pants, .code(nil)], "Gleich wieder: \(gap()) \(String(describing: w.duty))")
  jump(0.4); await pause()
  check(titles().count == 1, "Klingelt nochmal")
  await open(); await w.hold(); await pause()
  check(clock.loud.isEmpty && w.duty?.kind == .drill, "Aufgabe offen")
  await w.finish(); w.close(); await settle()
  check(clock.items.count == 8 && store.data.tasked == nil && store.data.up == nil && w.duty == nil, "Danach ist alles wie vorher: \(clock.items.count)")
  w.start(Wake.Duty(steps: [.math(3)], since: Date(), kind: .drill)); await w.hold(); w.check()
  check(w.duty?.kind == .drill && clock.items.count == 8, "Nur die Aufgabe: ohne Klingeln")
  await w.finish(skipped: true); w.close()
  check(w.duty == nil && store.data.tasked == nil, "Und zu")

  print("9. Ohne Aufgabe")
  at = await evening(nil)
  check(clock.items.count == 7 && clock.items.values.allSatisfy { $0.second == nil }, "Sieben normale Wecker, kein Schlummern: \(clock.items.count)")
  away(); go(to: at); jump(0.1); await pause()
  await clock.press(); await pause(1.8)
  check(store.data.up?.day == Day(Date()) && w.duty == nil && soon().isEmpty, "Aus heißt wach")
  ok = await w.test(after: 10)
  jump(0.2); await pause()
  check(ok && titles() == ["So klingelt es"], "Probe: \(titles())")
  await clock.press(); await pause(1.8)
  check(clock.items.values.allSatisfy { $0.title == "Guten Morgen" }, "Einmal reicht")

  print("10. Knifflige Momente")
  at = await evening()
  // Genau zur Weckzeit gleicht Ascend ab, bevor iOS so weit ist
  clock.lag = 1.5
  go(to: at)
  await settle()
  clock.lag = 0; await pause()
  check(titles() == ["Guten Morgen"], "Der Abgleich nimmt nichts weg, was gerade losgeht: \(titles())")
  // iOS nimmt nichts mehr an: Dann bleibt die Reserve stehen
  clock.room = 0
  await clock.press()
  check(soon() == [5], "Lieber die Reserve als gar nichts: \(soon())")
  clock.room = 60
  await open(); await w.finish(); w.close()
  // Aufgabe geändert, solange alles schon steht
  _ = await evening()
  store.update { $0.settings.wake?.job = nil }; await settle()
  check(clock.items.count == 7 && clock.items.values.allSatisfy { $0.second == nil }, "Aus: normale Wecker")
  store.update { $0.settings.wake?.job = .bed }; await settle()
  check(clock.items.count == 8 && clock.items.values.filter { $0.second == "Hose scannen" }.count == 8, "An: mit Aufgabe")
  // Eine halbe Minute vorher verschoben
  at = await evening(nil)
  go(to: at); jump(-0.5); await open()
  store.update { $0.settings.wake?.once = .init(day: Day(Date()), hour: 7) }; await settle()
  jump(1); await pause()
  check(clock.loud.isEmpty && soon() == [29], "Zur alten Zeit bleibt es still: \(titles()) \(soon())")
  jump(30); await pause()
  check(titles() == ["Guten Morgen"], "Zur neuen klingelt er: \(titles())")
  await clock.press()
  // Eine halbe Minute vorher ausgeschaltet
  at = await evening(nil)
  go(to: at); jump(-0.5); await open()
  store.update { $0.settings.wake = nil }; await settle()
  jump(1); await pause()
  check(clock.loud.isEmpty && clock.items.isEmpty, "Aus ist aus, auch kurz vorher: \(titles()) \(clock.items.count)")

  await lamps()
}

/// Der Wecker mit Lampe: Er gibt erst Ruhe, wenn sie leuchtet
@MainActor func wake(_ lamp: FakeLamp) async {
  LampService.shared.beat = 0.01
  // Nur die Lampe, keine Aufgabe
  var at = await evening(nil)
  lamp.on = false
  check(clock.items.count == 8 && clock.items.values.filter { $0.second == "Licht an" }.count == 8, "Mit Lampe, und die Reserve dazu: \(clock.items.count)")
  away(); go(to: at); jump(0.1); await pause(0.5)
  check(titles() == ["Guten Morgen"] && lamp.on && lamp.show["dimming"] == 100, "Klingelt, und das Licht ist an: \(lamp.show)")
  let cards = center.seen.count
  await clock.press(); await pause(0.6)
  check(clock.loud.isEmpty && soon().isEmpty && w.duty == nil && store.data.up?.day == Day(Date()), "Ausgemacht, Licht an, Ruhe: \(soon()) \(String(describing: w.duty))")
  check(!center.seen.dropFirst(cards).contains { $0.title.hasPrefix("Erst Licht") }, "Und keine Mitteilung dazu")

  // Lichtschalter aus
  at = await evening(nil)
  lamp.dead = true
  away(); go(to: at); jump(0.1); await pause(0.2)
  await clock.press(); await pause(5)
  check(clock.loud.isEmpty && (10...20).contains(gap()) && w.duty?.easy == true, "Ohne Licht keine Ruhe: \(gap())")
  check(center.seen.last?.title == "Erst Licht, dann Ruhe", "Sagt, woran es liegt: \(center.seen.last?.title ?? "")")
  jump(0.4); await pause()
  check(titles() == ["Erst Licht, dann Ruhe"], "Klingelt wieder: \(titles())")
  lamp.dead = false
  await clock.press(); await pause(1)
  check(lamp.on && w.duty == nil && soon().isEmpty && clock.loud.isEmpty, "Schalter an: Licht an und Ruhe: \(soon())")

  // Aufgabe und Lampe, mit Sonnenaufgang davor
  at = await evening(.bed)
  lamp.on = false
  away(); go(to: at); jump(-19.5); await pause(0.4)
  check(lamp.on && lamp.show["r"] == 255 && clock.loud.isEmpty, "Die Sonne geht schon auf: \(lamp.show)")
  go(to: at); jump(0.1); await pause(0.5)
  check(lamp.show["temp"] == 6500 && titles() == ["Guten Morgen"], "Tageslicht und Klingeln: \(lamp.show)")
  await clock.press(); await pause(0.6)
  check(quick() || gap() < 20 && gap() > 14, "Licht allein reicht nicht: \(gap())")
  check(w.duty?.steps == [.light, .pants, .code(nil)], "Drei Schritte: \(String(describing: w.duty?.steps))")
  await open(); await w.hold(); await w.finish(); w.close(); await settle()
  check(soon().isEmpty && store.data.up?.day == Day(Date()), "Geschafft")

  // Bei Papa ohne Lampe
  let next = Day(Date()) + 1
  store.update { $0.placeFor[next.iso] = .dad }
  at = await evening(nil)
  lamp.on = false
  check(clock.items.values.filter { $0.second == nil }.count == 1, "Bei Papa ein ganz normaler Wecker")
  away(); go(to: at); jump(-10); await pause(0.3); go(to: at); jump(0.1); await pause(0.3)
  await clock.press(); await pause(1.8)
  check(!lamp.on && soon().isEmpty && w.duty == nil, "Und keine Lampe: \(lamp.on) \(soon())")
}

Task { @MainActor in
  await run()
  print(bad == 0 ? "OK, \(good) Prüfungen" : "\(bad) Fehler, \(good) ok")
  exit(bad == 0 ? 0 : 1)
}
RunLoop.main.run()
