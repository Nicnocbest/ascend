import AlarmKit
import AppIntents
import Foundation
import LocalAuthentication
import UIKit
import UserNotifications

/// Spielt die Handyzeit durch: aufhalten, zahlen, Zeit läuft ab, Klingeln, gesperrtes iPhone, fehlender Kurzbefehl. iOS ist nachgebaut, die Uhr läuft in Sprüngen.
let center = UNUserNotificationCenter.current(), clock = AlarmManager.shared, app = UIApplication.shared
var bad = 0, good = 0
@MainActor func check(_ ok: Bool, _ what: @autoclosure () -> String, line: Int = #line) { if ok { good += 1 } else { bad += 1; print("    FEHLER Zeile \(line): \(what())") } }
typealias SetClock = @convention(c) (Int64) -> Void
typealias GetClock = @convention(c) () -> Int64
let setClock = unsafeBitCast(dlsym(nil, "zeit_set")!, to: SetClock.self), getClock = unsafeBitCast(dlsym(nil, "zeit_get")!, to: GetClock.self)
/// Die Uhr springt, und iOS stellt zu, was inzwischen fällig war
func jump(_ minutes: Double) async { let a = Date(); setClock(getClock() + Int64((minutes * 60).rounded())); await center.pass(from: a, to: Date()) }
func go(to d: Date) { setClock(getClock() + Int64(d.timeIntervalSinceNow.rounded(.up))) }
let store = AppStore.shared, gate = PhoneGate.shared
@MainActor func pause(_ seconds: Double = 0.4) async { try? await Task.sleep(for: .seconds(seconds)) }
let tik = Phone.App(name: "TikTok", link: "tiktok://")
/// Du tippst auf TikTok: iOS öffnet es und lässt den Kurzbefehl laufen, falls es ihn gibt
@MainActor var automation = true
@MainActor func tiktok() async { app.applicationState = .background; if automation { _ = try? await CheckPhone().perform() } }
@MainActor func left() -> Int { store.data.phone?.balance(store.data, on: Phone.day(Date())).left ?? -1 }
@MainActor func rings() -> [String] { clock.loud.map(\.item.title) }

@MainActor func run() async {
  PhoneGate.pace = 0.01
  Front.run = { app.applicationState = .active }
  app.applicationState = .active
  Notifier.listen()
  if !store.loaded { store.refreshDay() }
  go(to: Bedtime.date(15, Day(Date()) + 1)); store.refreshDay()

  print("1. Nichts eingerichtet")
  await tiktok()
  check(Front.count == 0 && gate.up == nil, "Ohne Regeln geht alles auf")

  print("2. Aufhalten und zahlen")
  store.update { $0.phone = Phone(rules: .init(apps: [tik]), since: Date()) }
  await tiktok()
  check(Front.count == 1 && gate.up == .blocked && app.applicationState == .active, "Ascend kommt dazwischen")
  check(store.data.phone?.asked != nil, "Merkt sich, dass die Sperre sitzt")
  LAContext.knows = false
  var ok = await gate.pay(15, tik)
  check(!ok && left() == 90, "Fremdes Gesicht zahlt nicht")
  LAContext.knows = true
  ok = await gate.pay(91, tik)
  check(!ok && left() == 90, "Mehr als da ist, geht nicht")
  ok = await gate.pay(15, tik)
  check(ok && left() == 75 && EarTone.shared.on, "Bezahlt, und Ascend bleibt wach")
  app.opens = { u in u.scheme == "tiktok" ? { Task { await tiktok() }; return true }() : false }
  ok = await gate.launch(tik); gate.close(); await pause()
  check(ok && Front.count == 1 && app.applicationState == .background && gate.up == nil, "TikTok bleibt offen: \(Front.count)")
  check(store.data.phone?.broken == nil, "Die Sperre hat sich gemeldet")

  print("3. Kurz raus und wieder rein, dann ist die Zeit um")
  await jump(5); await tiktok(); check(Front.count == 1, "Noch offen")
  await jump(8.2); await pause(); check(center.seen.contains { $0.id == "phone-soon" }, "Kurz vorher Bescheid")
  check(rings().isEmpty, "Klingelt noch nicht")
  await jump(2); await pause(0.25); await jump(0.05); await pause(0.1)
  check(rings() == ["Deine Handyzeit ist um"], "Klingelt: \(rings())")
  // Mit der Seitentaste stumm: iOS sagt nichts, also klingelt es gleich wieder
  clock.wipe(); await pause(0.4); await jump(0.05); await pause(0.05)
  check(rings() == ["Deine Handyzeit ist um"], "Und nochmal: \(rings())")
  await clock.press(); app.applicationState = .active; await pause(0.5); await jump(0.2); await pause()
  check(gate.up == .over && rings().isEmpty && !EarTone.shared.on, "Ausmachen führt zu Ascend, dann ist Ruhe: \(String(describing: gate.up)) \(rings())")
  gate.close(); await tiktok()
  check(Front.count == 2 && gate.up == .blocked, "Zurück geht es nur mit neuen Minuten")
  gate.close()

  print("4. Das iPhone liegt gesperrt in der Tasche")
  ok = await gate.pay(10, tik); app.applicationState = .background; app.isProtectedDataAvailable = false
  let cards = center.seen.count
  await jump(10.2); await pause(0.6); await jump(0.2); await pause()
  check(ok && rings().isEmpty && clock.items.isEmpty && !EarTone.shared.on, "Kein Klingeln im Unterricht: \(rings())")
  check(center.seen.dropFirst(cards).contains { $0.id == "phone-over" }, "Nur eine Mitteilung")
  app.isProtectedDataAvailable = true

  print("5. Der Kurzbefehl fehlt")
  automation = false; app.applicationState = .active
  ok = await gate.pay(5, tik); _ = await gate.launch(tik); app.applicationState = .background; await pause()
  check(store.data.phone?.broken == true && center.seen.last?.id == "phone-broken", "Merkt es und sagt Bescheid: \(center.seen.last?.id ?? "")")
  automation = true; await tiktok()
  check(store.data.phone?.broken == nil, "Und merkt, wenn es wieder geht")
  await jump(6); await pause(0.4); clock.wipe(); app.applicationState = .active; await pause(0.6)
  gate.close()

  print("6. Ausprobieren")
  let n = Front.count
  ok = await gate.probe(tik); await pause()
  check(ok && Front.count == n + 1 && gate.up == nil && !gate.probing, "Springt zurück, ohne nach Minuten zu fragen")

  print("7. Der Wecker lässt die Handyzeit in Ruhe")
  store.update { $0.settings.wake = Wake(work: true, free: true); $0.settings.wakeWork = 6.5; $0.settings.wakeFree = 6.5 }
  AlarmService.shared.sync(); await AlarmService.shared.settled()
  let id = UUID(); _ = try? await clock.schedule(id: id, configuration: AlarmManager.AlarmConfiguration<WakeInfo>(schedule: .fixed(Date().addingTimeInterval(60)), attributes: AlarmAttributes(presentation: AlarmPresentation(alert: .init(title: "Deine Handyzeit ist um")), metadata: WakeInfo(), tintColor: .white)))
  AlarmService.shared.sync(); await AlarmService.shared.settled()
  check(clock.items[id] != nil && clock.items.count > 5, "Beide stehen nebeneinander")
  gate.end(); check(store.data.phone == nil, "Ausgeschaltet"); await tiktok(); check(gate.up == nil, "Und alles geht wieder auf")
}
Task { @MainActor in await run(); print(bad == 0 ? "OK, \(good) Prüfungen" : "\(bad) von \(good + bad) fehlgeschlagen"); exit(bad == 0 ? 0 : 1) }
RunLoop.main.run()
