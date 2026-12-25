import AVFoundation
import AudioToolbox
import Foundation
import UIKit
import UserNotifications

let env = ProcessInfo.processInfo.environment, center = UNUserNotificationCenter.current()
var bad = 0, good = 0
func check(_ ok: Bool, _ what: @autoclosure () -> String, line: Int = #line) { if ok { good += 1 } else { bad += 1; print("    FEHLER Zeile \(line): \(what())") } }
typealias SetClock = @convention(c) (Int64) -> Void
typealias GetClock = @convention(c) () -> Int64
let setClock = unsafeBitCast(dlsym(nil, "zeit_set")!, to: SetClock.self), getClock = unsafeBitCast(dlsym(nil, "zeit_get")!, to: GetClock.self)
func jump(_ s: Double) { setClock(getClock() + Int64(s)) }
func wait(_ s: Double) async { try? await Task.sleep(for: .seconds(s)) }

@MainActor func file() -> AppData? { (try? Data(contentsOf: AppStore.folder.appendingPathComponent("data.json"))).flatMap { try? Storage.decode($0) } }
@MainActor func out() { UIApplication.shared.applicationState = .background; NotificationCenter.default.post(name: UIApplication.didEnterBackgroundNotification, object: nil) }
@MainActor func into() { NotificationCenter.default.post(name: UIApplication.willEnterForegroundNotification, object: nil); UIApplication.shared.applicationState = .active; NotificationCenter.default.post(name: UIApplication.didBecomeActiveNotification, object: nil) }

@MainActor func run() async {
  UIApplication.shared.applicationState = .active
  let store = AppStore.shared, head = Script.shared
  if env["TEIL"] == "2" {
    // Neuer Start: alles noch da
    let x = Posture.day(store.data, Day.today - Int(env["VOR"] ?? "0")!)
    print("  nach Neustart: gerade \(Int(x.good)), krumm \(Int(x.bent)), Warnungen \(x.warnings), am Stück \(Int(x.best)), Einmessung \(store.data.fit?.own == true)")
    check(x.good > 50 && x.bent > 5 && x.warnings >= 1 && store.data.fit?.own == true, "Daten überstehen den Neustart: \(x)")
    return
  }
  let s = PostureService.shared
  store.setPosture(PostureRules(always: false))
  var poses = 0
  s.onPose = { _, _, _ in poses += 1 }

  print("1. Einmessen")
  head.angle = 4
  s.beginFit()
  await wait(0.3)
  check(head.running && AVAudioPlayer.silence && s.feels() && s.phase == .off, "Sensor und Spur laufen")
  s.collect(); await wait(0.4)
  let a = s.collected()
  check(a != nil, "Gerade gemessen"); s.assume(a ?? Vec())
  head.angle = 34; s.slump = true
  s.collect(); await wait(0.4)
  let b = s.collected()
  s.finishFit(a ?? Vec(), b ?? Vec()); s.endFit()
  check(store.data.fit?.own == true && abs((store.data.fit?.bent ?? 0) - 30) < 0.5, "Krumm sind 30 Grad: \(String(describing: store.data.fit))")
  check(!head.running && !AVAudioPlayer.silence && !AVAudioSession.sharedInstance().active, "Danach läuft nichts weiter")
  check(abs(s.limit - 16.5) < 0.5, "Grenze \(s.limit)")

  print("2. Messen, krumm werden, Warnung, wieder gerade")
  head.angle = 4; head.sent = 0
  s.start()
  check(s.phase == .waiting && AVAudioPlayer.silence, "Wartet")
  await wait(2)
  check(s.phase == .on && s.state == .good && s.angle == 0, "Gerade: \(s.phase) \(s.state) \(s.angle)")
  let tones = AVAudioPlayer.sounds, vib = buzzed
  head.angle = 32
  await wait(0.35)
  check(s.state == .bent && s.left > 0 && s.left <= 5, "Krumm, Warnung in \(s.left)")
  await wait(0.6)
  check(s.state == .warned && AVAudioPlayer.sounds == tones + 1 && buzzed == vib + 1 && s.angle == 28, "Gewarnt: \(s.state) \(AVAudioPlayer.sounds - tones) \(s.angle)")
  await wait(3)
  check(AVAudioPlayer.sounds == tones + 2, "Nach 30 Sekunden nochmal: \(AVAudioPlayer.sounds - tones)")
  head.angle = 4
  await wait(1.2)
  check(s.state == .good && AVAudioPlayer.sounds == tones + 3, "Wieder gerade, freundlicher Ton: \(AVAudioPlayer.sounds - tones)")
  var x = s.today(store.data, store.today)
  check(abs(x.total - head.sent) < 13 && x.warnings == 1 && x.bent > 30 && x.bent < 48, "Zeiten stimmen: \(x) gesendet \(head.sent)")
  check(poses > 300, "Figur bewegt sich: \(poses)")

  print("3. Training hält an und geht danach weiter")
  s.hold(true)
  check(s.held && !head.running && s.look == .idle && AVAudioPlayer.silence, "Angehalten")
  let before = s.today(store.data, store.today)
  check(abs(before.total - head.sent) < 0.3 && s.fresh == PostureDay(), "Alles bis dahin ist gespeichert: \(before.total) von \(head.sent)")
  await wait(1.5)
  check(s.today(store.data, store.today) == before && s.phase == .on || s.phase == .waiting, "Zählt nicht mit")
  s.hold(false)
  await wait(1.2)
  check(s.phase == .on && head.running && s.today(store.data, store.today).good > before.good, "Läuft weiter")

  print("4. Im Hintergrund wird gemessen, aber nichts gezeichnet")
  head.angle = 4
  center.open = false
  out()
  let p = poses, ang = s.angle, st = s.streak
  check(abs((file().map { Posture.day($0, Day.today) }?.total ?? 0) - head.sent) < 0.5, "Beim Weggehen steht alles in der Datei")
  head.angle = 33
  await wait(1.5)
  check(poses == p && s.angle == ang && s.state == .good, "Nichts gezeichnet: \(poses - p) \(s.angle) \(ang) \(s.state) \(st)")
  let safe = await center.list().pending["posture-lost"]?.at?.timeIntervalSince(Date()) ?? 0
  check(safe > 290 && safe < 301, "Falls iOS Ascend beendet, steht eine Mitteilung bereit: \(safe)")
  check(center.seen.last?.title == "Du sitzt krumm" && center.seen.last?.loud == false, "Mitteilung kam: \(center.seen.map(\.title))")
  check(center.seen.last?.body.contains("29°") == true && buzzed == vib + 3, "Mit dem Winkel, und das iPhone vibriert auch bei „Nicht stören“: \(center.seen.last?.body ?? "")")
  AVAudioSession.sharedInstance().active = false; try? AVAudioSession.sharedInstance().setActive(false)
  check(!AVAudioPlayer.silence, "Spur angehalten")
  await wait(1.3)
  check(AVAudioPlayer.silence, "Spur läuft nach einer Sekunde wieder")
  head.angle = 4
  await wait(0.5)
  let still = await center.list()
  check(still.delivered["posture"] != nil, "Bleibt noch liegen, damit du sie siehst")
  jump(21); await wait(1.3)
  let left = await center.list()
  check(left.delivered["posture"] == nil, "Und ist nach zwanzig Sekunden weg")
  into()
  check(s.state == .good && s.angle == 0, "Beim Öffnen stimmt es sofort: \(s.state) \(s.angle)")
  let calm = await center.list().pending["posture-lost"]
  check(calm == nil, "Und die Mitteilung ist wieder weg")
  await wait(1.1)
  x = s.today(store.data, store.today)
  check(abs(x.total - head.sent) < 13 && x.warnings == 2, "Nichts verloren: \(x.total) von \(head.sent), Warnungen \(x.warnings)")

  print("5. Pause, danach von allein weiter")
  s.pause(5)
  check(!head.running && s.look == .idle, "Pause")
  await wait(1.2)
  if case .paused = s.phase {} else { check(false, "Noch Pause: \(s.phase)") }
  jump(300)
  await wait(1.5)
  check(s.phase == .on && head.running, "Weiter: \(s.phase)")

  print("6. AirPods raus und wieder rein")
  head.angle = nil
  await wait(4)
  check(s.phase == .waiting && s.look == .idle, "Wartet: \(s.phase)")
  head.angle = 5
  await wait(0.3)
  check(s.phase == .on, "Gleich wieder da")
  head.angle = nil
  await wait(4)
  jump(601)
  await wait(1.3)
  check(s.phase == .off && !AVAudioPlayer.silence && !head.running, "Nach zehn Minuten ohne AirPods ist Schluss: \(s.phase)")

  let count = center.seen.count
  check(count == 1, "Auf der Seite selbst kommt dazu keine Mitteilung: \(center.seen.map(\.title))")
  head.angle = 4; s.start(); await wait(0.5)
  out(); head.angle = nil
  await wait(4)
  check(s.phase == .waiting, "Wartet im Hintergrund: \(s.phase)")
  jump(601)
  await wait(1.5)
  check(s.phase == .off && !AVAudioPlayer.silence && center.seen.last?.title == "Haltung wird nicht mehr gemessen", "Sagt Bescheid: \(center.seen.map(\.title))")
  let off = await center.list().pending["posture-lost"]
  check(off == nil, "Beendet, dann auch keine zweite Mitteilung")
  into()
  check(s.phase == .off && !head.running, "Bleibt aus")
  head.angle = 4; s.start()
  let gone = await center.list()
  check(gone.delivered["posture"] == nil, "Beim Starten verschwindet die Mitteilung")
  s.stop()

  print("7. Mitternacht")
  head.angle = 4; head.sent = 0
  let old = Day.today
  let was = Posture.day(store.data, old)
  let left2 = Calendar.current.startOfDay(for: Date().addingTimeInterval(86400)).timeIntervalSince(Date())
  s.start()
  jump(left2 - 3)
  await wait(5.2)
  s.stop()
  let one = Posture.day(store.data, old), two = Posture.day(store.data, old + 1)
  print("  gestern +\(Int(one.total - was.total)), heute \(Int(two.total)), am Stück \(Int(two.best)), gesendet \(Int(head.sent))")
  check(abs(one.total - was.total + two.total - head.sent) < 0.5 && two.total > 10 && two.total < 32 && two.best <= two.total + 0.01, "Tage sauber getrennt")
  check(!head.running && !AVAudioPlayer.silence && s.fresh == PostureDay(), "Beendet")

  print("8. Am nächsten Tag gestartet, zählt nicht zum Vortag")
  jump(86400)
  let then = Posture.day(store.data, old + 1)
  s.start()
  await wait(2.2)
  s.stop()
  check(Posture.day(store.data, old + 1) == then && Posture.day(store.data, old + 2).total > 10, "Richtiger Tag: \(Posture.day(store.data, old + 2))")

  print("9. Einmessen abgebrochen und weggegangen")
  s.beginFit(); await wait(0.2); out()
  check(!head.running && !AVAudioPlayer.silence, "Im Hintergrund läuft nichts weiter")
  into()
  check(head.running && AVAudioPlayer.silence, "Beim Zurückkommen geht es weiter")
  s.endFit()
  check(!head.running && !AVAudioPlayer.silence, "Zu Ende")

  print("10. Während der Messung neu eingemessen")
  s.start(); await wait(0.5)
  let sum = s.today(store.data, Day.today).total
  s.beginFit(); await wait(0.6)
  check(abs(s.today(store.data, Day.today).total - sum) < 6 && head.running, "Zählt beim Einmessen nicht mit")
  s.endFit(); await wait(1.3)
  check(s.phase == .on && s.today(store.data, Day.today).total > sum, "Danach läuft die Messung weiter")
  store.setPosture(PostureRules(strict: .strict, delay: 3, always: false))
  check(abs(s.limit - 11.5) < 0.6, "Strenger: \(s.limit)")

  print("11. Neu eingemessen, Seite noch offen: zählt und warnt schon wieder")
  store.setPosture(PostureRules(always: false))
  head.angle = 4; await wait(0.5)
  s.beginFit(); await wait(0.2)
  s.refit(); s.collect(); await wait(0.4); let c = s.collected()!
  head.angle = 34; s.collect(); await wait(0.4); let e = s.collected()!
  var x1 = s.today(store.data, Day.today)
  s.finishFit(c, e)
  await wait(2.2)
  var x2 = s.today(store.data, Day.today)
  check(x2.bent > x1.bent + 5 && x2.warnings == x1.warnings + 1, "Krumm sitzen geblieben: \(x1) \(x2)")
  s.endFit(); head.angle = 4
  await wait(1.5)
  check(s.phase == .on && s.state == .good, "Läuft nach dem Schließen weiter: \(s.phase) \(s.state)")
  // Mittendrin weggegangen: geht mit den alten Werten weiter
  s.beginFit(); s.refit(); s.collect(); await wait(0.2)
  x1 = s.today(store.data, Day.today); out(); await wait(1.5); into(); await wait(1.1)
  x2 = s.today(store.data, Day.today)
  check(x2.good > x1.good + 10 && s.collected() == nil, "Misst weiter: \(x1) \(x2)")
  s.endFit()

  print("12. Offenes Training hält Ascend nicht wach")
  await wait(0.5)
  s.hold(true); out()
  let none = await center.list().pending["posture-lost"]
  check(!AVAudioPlayer.silence && !head.running && s.active && none == nil, "Spur ist aus")
  await wait(1.3)
  check(!AVAudioPlayer.silence, "Bleibt aus")
  into(); await wait(1.2)
  check(!AVAudioPlayer.silence && s.held, "Auch beim Zurückkommen")
  s.hold(false); await wait(0.4)
  check(AVAudioPlayer.silence && head.running && s.phase == .on, "Nach dem Training misst es weiter: \(s.phase)")
  s.pause(5); s.hold(true); out(); into(); s.hold(false)
  check(AVAudioPlayer.silence, "Pause über ein Training hinweg läuft weiter")

  print("13. Im Liegen zählt nichts")
  s.start(); await wait(1.2)
  head.angle = -70; await wait(0.3)
  x1 = s.today(store.data, Day.today)
  let count2 = AVAudioPlayer.sounds
  check(s.flat && s.look == .idle, "Auf dem Rücken")
  await wait(1.5)
  head.angle = 15; head.side = 80; await wait(1.8)
  x2 = s.today(store.data, Day.today)
  check(s.flat && abs(x2.total - x1.total) < 4 && x2.warnings == x1.warnings && AVAudioPlayer.sounds == count2, "Nichts gezählt, nicht gewarnt: \(x1) \(x2)")
  head.angle = 4; head.side = 0; await wait(1.3)
  check(!s.flat && s.today(store.data, Day.today).good > x2.good && s.look == .good, "Aufgesetzt, geht weiter")

  print("14. Ohne AirPods kommt kein Ton aus dem iPhone")
  s.pause(5); AVAudioSession.sharedInstance().ears = false; head.angle = nil
  let count3 = AVAudioPlayer.sounds
  jump(300); await wait(1.5)
  check(s.phase == .waiting && AVAudioPlayer.sounds == count3, "Pause zu Ende, aber still: \(s.phase) \(AVAudioPlayer.sounds - count3)")
  s.tone.sample()
  check(AVAudioPlayer.sounds == count3 + 1, "Selbst angetippt darf er klingen")
  AVAudioSession.sharedInstance().ears = true; head.angle = 4
  s.pause(5); head.denied = true; jump(300); await wait(2.5)
  check(s.phase == .off && AVAudioPlayer.sounds == count3 + 1 && !AVAudioPlayer.silence, "Erlaubnis weg: Schluss, ohne zu piepen")
  head.denied = false

  print("15. Bewegung verboten")
  s.stop(); head.denied = true; s.start()
  check(s.denied && s.phase == .off && !head.running, "Startet nicht")
  head.denied = false; s.start()
  check(!s.denied && s.phase == .waiting, "Erlaubt geht wieder")
  s.stop()

  print("16. Misst von allein")
  store.setPosture(PostureRules())
  check(s.phase == .waiting && AVAudioPlayer.silence && head.running, "Eingeschaltet, geht sofort los: \(s.phase)")
  await wait(0.4); check(s.phase == .on, "Und misst")
  s.finish()
  check(s.phase == .off && s.skipped == Day.today, "Selbst beendet")
  s.auto(); check(s.phase == .off, "Heute nicht nochmal von allein")
  jump(86400); s.auto(); check(s.phase == .waiting, "Morgen wieder")
  head.angle = nil; await wait(4); out()
  jump(3 * 3600); await wait(1.5)
  check(s.phase == .waiting && AVAudioPlayer.silence, "Wartet auch nach drei Stunden ohne AirPods: \(s.phase)")
  let quietly = await center.list().pending["posture-lost"]
  check(quietly == nil, "Ohne AirPods im Ohr steht keine Mitteilung bereit")
  let before2 = center.seen.count
  head.angle = 4; NotificationCenter.default.post(name: AVAudioSession.routeChangeNotification, object: nil); await wait(0.6)
  check(s.phase == .on, "AirPods rein, misst sofort weiter: \(s.phase)")
  let ready = await center.list().pending["posture-lost"]
  check(ready != nil, "Jetzt steht sie bereit")
  head.angle = 34; await wait(1.4)
  check(center.seen.count == before2 + 1 && center.seen.last?.title == "Du sitzt krumm", "Warnt im Hintergrund: \(center.seen.map(\.title))")
  head.angle = 4; await wait(0.8); into()
  s.onPose = nil; head.angle = 34; await wait(1.4)
  check(center.seen.count == before2 + 2, "Auch in der offenen App, wenn eine andere Seite zu sehen ist")
  head.angle = 4; await wait(0.8)
  let page = PostureLog.shared.lines
  check(page.contains { $0.contains("Ascend zu, Ton läuft") } && page.contains { $0.contains("wieder offen") } && page.count <= 150, "Protokoll: \(page.suffix(6))")
  store.setPosture(PostureRules(always: false)); check(s.phase == .on, "Ausgeschaltet, die laufende Messung bleibt")
  s.stop(); s.auto(); check(s.phase == .off, "Ohne die Einstellung startet nichts von allein")

  print("17. Stimme im Training")
  let coach = CoachService.shared, session = AVAudioSession.sharedInstance()
  func said() -> [String] { defer { AVSpeechSynthesizer.said = []; AVSpeechSynthesizer.ducks = [] }; return AVSpeechSynthesizer.said }
  _ = said()
  let gym = Workout(store.data, day: Day.today, focus: .push, place: .home)
  check(!AVAudioPlayer.silence, "Vorher läuft nichts")
  coach.begin(); coach.follow(gym)
  check(coach.speaks && AVAudioPlayer.silence, "Mit AirPods von allein")
  check(AVSpeechSynthesizer.ducks == [true], "Solange Ascend offen ist, wird die Musik leiser")
  check(said().first?.hasPrefix("Los geht's. Bankdrücken.") == true, "Sagt die erste Übung an")
  gym.completeSet(); gym.hurry(118); coach.follow(gym)
  out(); await wait(2.6)
  check(AVSpeechSynthesizer.ducks == [false], "Bei gesperrtem iPhone über die leise Spur: \(AVSpeechSynthesizer.ducks)")
  check(said() == ["Los. Satz 2. 8 Mal."], "Die Pause ist um, auch wenn Ascend zu ist")
  into(); gym.endRest(); coach.follow(gym)
  check(said().isEmpty, "Beim Aufmachen nicht nochmal")
  gym.completeSet(); coach.follow(gym); gym.endRest(); coach.follow(gym)
  check(said().count == 1, "Selbst weitergetippt: Sie sagt den Satz an")
  gym.completeSet(); gym.hurry(89.5); coach.follow(gym); gym.endRest(); coach.follow(gym)
  let once = said(); check(once.count == 1 && once[0].hasPrefix("Los. "), "Genau am Ende der Pause nur einmal: \(once)")

  // Ohne Kopfhörer still, außer du willst es
  session.ears = false; NotificationCenter.default.post(name: AVAudioSession.routeChangeNotification, object: nil); await wait(0.2)
  check(!coach.speaks && !AVAudioPlayer.silence, "AirPods raus: keine Stimme im Raum, und Ascend darf schlafen")
  gym.skip(); coach.follow(gym); check(said().isEmpty, "Bleibt still")
  coach.toggle(); check(coach.speaks && AVAudioPlayer.silence && said() == ["Stimme an."], "Selbst eingeschaltet, auch laut")
  coach.toggle(); check(!coach.speaks && !AVAudioPlayer.silence && store.data.settings.coach == false, "Und wieder aus")
  store.update { $0.settings.coach = nil }
  session.ears = true; NotificationCenter.default.post(name: AVAudioSession.routeChangeNotification, object: nil); await wait(0.2)
  check(coach.speaks && AVAudioPlayer.silence, "AirPods rein, spricht weiter")

  // Haltung und Stimme teilen sich die Spur
  head.angle = 4; s.start(); await wait(0.4); s.hold(true)
  coach.end()
  check(AVAudioPlayer.silence && s.active, "Training vorbei: Die Haltung braucht die Spur noch")
  coach.begin(); coach.follow(gym); s.stop()
  check(AVAudioPlayer.silence, "Haltung aus: Die Stimme braucht sie noch")
  coach.end(); s.hold(false)
  check(!AVAudioPlayer.silence && !session.active, "Erst jetzt ist Ruhe")
  _ = said()

  print("18. Wecker ausgemacht")
  Notifier.listen()
  store.update { $0.settings.morningReminder = true; $0.up = nil; $0.checks[Day.today.iso] = nil }
  out()
  let quietly2 = center.seen.count
  await store.tell(); check(store.data.up == nil && center.seen.count == quietly2, "Ohne ein Zeichen bleibt es still")
  await store.tell(rose: true); await wait(0.2)
  check(store.data.up?.day == Day.today, "Ausgemacht heißt wach")
  check(center.seen.count == quietly2 + 1 && center.seen.last?.title == "Guten Morgen" && center.seen.last?.loud == true, "Die Mitteilung vom Morgen kommt sofort: \(center.seen.map(\.title).suffix(3))")
  await store.tell(rose: true); await wait(0.2)
  check(center.seen.count == quietly2 + 1, "Und nur einmal")
  into()
  s.start()
  NotificationCenter.default.post(name: UIApplication.willTerminateNotification, object: nil)
  store.drilled(); store.save()
  check(file().map { Posture.day($0, store.today) }?.drill == true, "Übungen gespeichert")
}

Task { @MainActor in
  await run()
  print(bad == 0 ? "OK, \(good) Prüfungen" : "\(bad) Fehler, \(good) ok")
  exit(bad == 0 ? 0 : 1)
}
RunLoop.main.run()
