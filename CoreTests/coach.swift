import Foundation

/// Was die Stimme im Training sagt
@MainActor
func testCoach() {
    let day = Day(2027, 1, 20)
    var d = AppData(startDay: day - 30)
    let push = Workout(d, day: day, focus: .push, place: .home)
    let bench = push.exercise
    check(bench.id == "bench" && Coach.hello(push) == "Los geht's. Bankdrücken. 18,75 Kilo pro Seite, 8 Mal.", Coach.hello(push))
    check(!Coach.set(push).contains("kg") && !Coach.set(push).contains(Num.gap), "Alles zum Vorlesen")

    // Pause nach dem ersten Satz: zehn Sekunden vorher und am Ende
    push.completeSet()
    var l = Coach.rest(push, 120, fresh: true)
    check(l == [.init(after: 110, text: "Noch zehn Sekunden."), .init(after: 120, text: "Los. Satz 2. 8 Mal.")], "Pause: \(l)")
    check(Coach.rest(push, 20, fresh: false) == [.init(after: 20, text: "Los. Satz 2. 8 Mal.")], "Kurze Pause ohne Vorwarnung")
    push.endRest()
    check(Coach.set(push) == "Satz 2. 8 Mal." && Coach.hello(push) == "Weiter geht's. Satz 2. 8 Mal.", Coach.set(push))
    push.reps = 10
    check(Coach.set(push) == "Satz 2. 10 Mal.", "Was du verstellt hast, zählt")
    push.completeSet(); push.endRest()
    check(push.open ? Coach.set(push) == "Letzter Satz. So viele, wie sauber gehen." : Coach.set(push) == "Letzter Satz. 8 Mal.", Coach.set(push))

    // Neue Übung: gleich ansagen, danach nur noch kurz
    push.completeSet()
    l = Coach.rest(push, 90, fresh: true)
    check(l.count == 3 && l[0].after == 1 && l[0].text.hasPrefix("Als Nächstes \(push.exercise.name)"), "Neue Übung: \(l)")
    check(l[2].text.hasPrefix("Los. ") && !l[2].text.contains(push.exercise.name), "Danach nur noch: \(l[2].text)")
    check(Coach.rest(push, 100, fresh: false).count == 2, "Nach +30 Sekunden nicht nochmal")

    // Von einer Stange zur nächsten: was runter und drauf muss
    d.swaps = [:]
    let pull = Workout(d, day: day, focus: .pull, place: .home)
    var heard: [String] = []
    while pull.phase != .finish {
        let was = pull.phase
        if case .rest = was { heard += Coach.rest(pull, 60, fresh: true).map(\.text); pull.endRest() } else { heard.append(Coach.set(pull)); pull.completeSet() }
    }
    heard.append(Coach.done(pull))
    check(heard.allSatisfy { !$0.contains("kg") && !$0.contains("  ") && !$0.contains("..") && !$0.contains(Num.gap) && !$0.contains(": .") }, "Nichts Unaussprechbares: \(heard.filter { $0.contains("kg") || $0.contains("..") })")
    check(heard.contains { $0.contains("Als Nächstes Bizeps-Curls, 12,5 Kilo plus Stange.") && ($0.contains("runter") || $0.contains("drauf")) }, "Umbauen: \(heard.filter { $0.contains("Curls") })")
    check(heard.contains { $0.contains("pro Arm") } || !pull.list.contains { $0.note.contains("je Arm") }, "Je Arm")
    check(heard.last!.hasPrefix("Training geschafft. \(pull.setsDone) Sätze in "), heard.last!)
    let holds = pull.list.filter { $0.kind == .hold }
    check(holds.isEmpty || heard.contains { $0.contains("Sekunden halten") }, "Halten")

    check(Coach.hold(45) == [.init(after: 23, text: "Halbzeit."), .init(after: 35, text: "Noch zehn."), .init(after: 45, text: "Geschafft.")], "Halteübung: \(Coach.hold(45))")
    check(Coach.hold(15) == [.init(after: 15, text: "Geschafft.")], "Kurz gehalten")

    // Locker, Stufen und nichts gemacht
    var easy = d
    easy.formFor = [day.iso: .easy]
    check(Coach.hello(Workout(easy, day: day, focus: .push, place: .home)).hasPrefix("Los geht's. Heute locker. Bankdrücken."), Coach.hello(Workout(easy, day: day, focus: .push, place: .home)))
    var steps = d
    steps.states["pushUpFeet"] = { var s = d.state("pushUpFeet"); s.level = 1; return s }()
    let w = Workout(steps, day: day, focus: .push, place: .home)
    while w.exercise.id != "pushUpFeet", w.phase != .finish { w.skip() }
    if w.phase != .finish { check(Coach.set(w).hasPrefix("Liegestütze, Füße hoch. 3 Sekunden runter, "), Coach.set(w)) }
    check(Coach.done(Workout(d, day: day, focus: .push, place: .home)) == "", "Ohne einen Satz sagt sie nichts")

    // Aufwärmen
    let warm = Warmup.steps(d, .push, list: push.list, doses: push.doses)
    check(warm.map(Coach.step).allSatisfy { !$0.contains("kg") && $0.hasSuffix(".") }, "Aufwärmen: \(warm.map(Coach.step))")
    check(warm.map(Coach.step).contains("Bankdrücken. Leere Stange, 10 Mal. Zum Reinkommen. Schultern nach hinten unten, langsam runter."), "Leichter Satz: \(warm.map(Coach.step).last ?? "")")

    // Jeder neue Satz und jede Pause ist ein Ereignis, Verstellen nicht
    let b = Workout(d, day: day, focus: .push, place: .home), first = Coach.Beat(b)
    b.reps += 1; b.load += 1.25
    check(Coach.Beat(b) == first, "Verstellen ist nichts Neues")
    b.skip()
    check(Coach.Beat(b) != first, "Übersprungen schon")
}
