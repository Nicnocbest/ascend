import AudioToolbox
import SwiftUI
import UIKit

/// Läuft das Training durch: Satz, Pause, nächster Satz
@MainActor
@Observable
final class Workout {
    enum Phase: Equatable {
        case set
        /// Halteübung läuft bis
        case holding(Date)
        case rest(Date, total: Int)
        case finish
    }

    let day: Day
    let focus: Focus
    let place: Place
    let list: [Exercise]
    /// Was heute bei jeder Übung ansteht, nach Tagesform und Woche
    let doses: [Dose]
    let started: Date
    private(set) var states: [String: ExerciseState]
    private(set) var logs: [ExerciseLog]
    private(set) var index = 0
    private(set) var phase: Phase = .set
    /// Was beim letzten Mal ging
    let last: [String: ExerciseLog]
    var reps = 0
    var load = 0.0

    init(_ data: AppData, day: Day, focus: Focus, place: Place) {
        self.day = day
        self.focus = focus
        self.place = place
        let list = Planner.exercises(data, focus, place)
        self.list = list
        states = Dictionary(uniqueKeysWithValues: list.map { ($0.id, data.state($0.id)) })
        last = Dictionary(uniqueKeysWithValues: list.compactMap { e in Strength.last(data, e.id, before: day).map { (e.id, $0) } })
        let fresh = Dosing.doses(data, list, form: Readiness.of(data, on: day).form, phase: Block.phase(data, on: day))
        if let d = data.draft, d.day == day, d.focus == focus, d.place == place, d.logs.map(\.id) == list.map(\.id) {
            logs = d.logs
            index = min(d.index, list.count - 1)
            started = d.started
            // Ein angefangenes Training ändert sich mittendrin nicht mehr
            doses = d.doses.flatMap { $0.count == list.count ? $0 : nil } ?? fresh
        } else {
            logs = list.map { ExerciseLog(id: $0.id, target: data.state($0.id).target, sets: []) }
            started = Date()
            doses = fresh
        }
        load_()
        if zip(logs, doses).allSatisfy({ $0.sets.count >= $1.sets }) { phase = .finish }
    }

    var exercise: Exercise { list[index] }
    var dose: Dose { doses[index] }
    var state: ExerciseState { states[exercise.id]! }
    var setNumber: Int { min(dose.sets, logs[index].sets.count + 1) }
    /// Letzter Satz: so viele, wie sauber gehen
    var open: Bool { dose.open && setNumber == dose.sets }
    var draft: Draft { Draft(day: day, focus: focus, place: place, started: started, index: index, logs: logs, doses: doses) }
    var setsDone: Int { logs.reduce(0) { $0 + $1.sets.count } }
    var repsDone: Int {
        var n = 0
        for (l, e) in zip(logs, list) where e.kind != .hold { for s in l.sets { n += s.reps } }
        return n
    }
    var minutes: Int { max(1, Int(Date().timeIntervalSince(started) / 60)) }

    private func load_() {
        reps = state.target
        load = logs[index].sets.last?.load ?? dose.load
    }

    func progress(_ i: Int) -> Double { min(1, Double(logs[i].sets.count) / Double(doses[i].sets)) }

    func startHold() { phase = .holding(Date().addingTimeInterval(Double(reps))) }

    func completeSet(_ done: Int? = nil) {
        logs[index].sets.append(SetLog(reps: done ?? reps, load: load, level: state.level))
        let e = exercise
        if logs[index].sets.count < dose.sets {
            phase = .rest(Date().addingTimeInterval(Double(e.rest)), total: e.rest)
        } else if index + 1 < list.count {
            index += 1
            load_()
            phase = .rest(Date().addingTimeInterval(90), total: 90)
        } else {
            phase = .finish
        }
        if case let .rest(until, _) = phase {
            Notifier.rest(after: Int(until.timeIntervalSinceNow.rounded()), "\(exercise.name), Satz \(setNumber) von \(dose.sets)")
        }
    }

    func undo() {
        if logs[index].sets.isEmpty, index > 0 { index -= 1 }
        guard !logs[index].sets.isEmpty else { return }
        let l = logs[index].sets.removeLast()
        reps = l.reps
        load = l.load
        phase = .set
        Notifier.cancelRest()
    }

    func endRest() {
        phase = .set
        reps = state.target
        Notifier.cancelRest()
    }

    func moreRest() {
        if case let .rest(until, total) = phase {
            let u = max(until, Date()).addingTimeInterval(30)
            phase = .rest(u, total: total + 30)
            Notifier.rest(after: Int(u.timeIntervalSinceNow.rounded()), exercise.name)
        }
    }

    /// Nur für die Vorschau: Pause ein Stück vorspulen
    func hurry(_ seconds: Double) {
        if case let .rest(until, total) = phase { phase = .rest(until.addingTimeInterval(-seconds), total: total) }
    }

    /// Rest der Übung überspringen
    func skip() {
        if index + 1 < list.count { index += 1; load_(); phase = .set } else { phase = .finish }
        Notifier.cancelRest()
    }

    var canUndo: Bool { logs.contains { !$0.sets.isEmpty } }
    var shoulderMoves: [Exercise] { list.enumerated().filter { $0.element.shoulder && !logs[$0.offset].sets.isEmpty }.map(\.element) }

    /// Log mit allem, was zum Bewerten dazugehört
    private func log(_ i: Int, _ pain: Set<String>) -> ExerciseLog {
        var l = logs[i]
        if list[i].shoulder { l.pain = pain.contains(list[i].id) }
        if doses[i].sets != list[i].sets { l.planned = doses[i].sets }
        if doses[i].light { l.light = true }
        return l
    }

    /// Neue Werte für das nächste Mal. pain: Übungen, bei denen die Schulter gezwickt hat.
    func outcomes(pain: Set<String>) -> [(exercise: Exercise, outcome: Progression.Outcome)] {
        list.indices.map { i in
            let e = list[i], l = log(i, pain)
            var s = states[e.id]!
            // Hast du beim Training mehr aufgelegt, zählt das. An lockeren Tagen bleibt dein echtes Gewicht stehen.
            if e.kind == .weight, !doses[i].light, let used = l.sets.last?.load, used != s.load { s.load = used }
            return (e, Progression.next(e, s, l))
        }
    }

    func session(pain: Set<String>) -> Session {
        let l = logs.indices.map { log($0, pain) }.filter { !$0.sets.isEmpty }
        return Session(day: day, focus: focus, place: place, minutes: minutes, logs: l, light: doses.contains(where: \.light) ? true : nil)
    }
}

struct WorkoutView: View {
    var focus: Focus
    var place: Place
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var w: Workout?
    @State private var help: Exercise?
    @State private var leaving = false
    @State private var pain: Set<String> = []
    @State private var beat = 0

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            if let w {
                if case let .rest(until, total) = w.phase {
                    Sunrise(until: until, total: total).ignoresSafeArea().transition(.opacity)
                }
                if w.phase == .finish {
                    Summit(workout: w).ignoresSafeArea().transition(.opacity)
                }
                VStack(spacing: 0) {
                    top(w)
                    switch w.phase {
                    case .set: set(w).transition(.opacity)
                    case let .holding(until): holding(w, until).transition(.opacity)
                    case let .rest(until, _): rest(w, until).transition(.opacity)
                    case .finish: finish(w).transition(.opacity)
                    }
                }
                .padding(.horizontal, 24)
            }
        }
        .animation(.easeInOut(duration: 0.3), value: w?.phase)
        .onAppear {
            if w == nil {
                let n = Workout(store.data, day: store.today, focus: focus, place: place)
                if let o = Demo.value("-open") {
                    if o == "workout-rest" { n.completeSet(); n.endRest(); n.completeSet(); n.hurry(Double(Demo.value("-late") ?? "0") ?? 0) }
                    if o == "workout-end" || o == "push-end" { while n.phase != .finish { n.completeSet(); if case .rest = n.phase { n.endRest() } } }
                    if o == "workout" { for _ in 0..<(Int(Demo.value("-sets") ?? "9") ?? 9) { n.completeSet(); n.endRest() } }
                }
                w = n
            }
            UIApplication.shared.isIdleTimerDisabled = true
            if !Demo.isOn { Task { _ = await Notifier.allow() } }
        }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false; Notifier.cancelRest() }
        .sheet(item: $help) { ExerciseView(exercise: $0) }
        .sensoryFeedback(.success, trigger: beat)
        .confirmationDialog("Training beenden?", isPresented: $leaving, titleVisibility: .visible) {
            Button("Später weitermachen") { if let w { store.update { $0.draft = w.draft } }; dismiss() }
            Button("Bis hier speichern") { w.map(save) }
            Button("Verwerfen", role: .destructive) { store.update { $0.draft = nil }; dismiss() }
        }
    }

    private func keep(_ w: Workout) { store.update { $0.draft = w.draft } }

    private func save(_ w: Workout) {
        let s = w.session(pain: pain)
        guard !s.logs.isEmpty else { store.update { $0.draft = nil }; dismiss(); return }
        store.finish(s, Dictionary(uniqueKeysWithValues: w.outcomes(pain: pain).map { ($0.exercise.id, $0.outcome.state) }))
        dismiss()
    }

    // MARK: Kopfzeile

    private func top(_ w: Workout) -> some View {
        HStack(spacing: 14) {
            Button { if w.canUndo { leaving = true } else { dismiss() } } label: { GlassIcon(name: "xmark", size: 15) }
                .accessibilityLabel("Beenden")
            HStack(spacing: 5) {
                ForEach(w.list.indices, id: \.self) { i in
                    GeometryReader { g in
                        Capsule().fill(Color.white.opacity(0.24))
                        Capsule().fill(.white).frame(width: g.size.width * w.progress(i))
                    }
                    .frame(height: 4)
                }
            }
            .animation(.snappy, value: w.logs)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Übung \(w.index + 1) von \(w.list.count)")
            Button { w.undo(); keep(w) } label: { GlassIcon(name: "arrow.uturn.backward", size: 15) }
                .opacity(w.canUndo ? 1 : 0)
                .disabled(!w.canUndo)
                .accessibilityLabel("Letzten Satz zurücknehmen")
        }
        .buttonStyle(.plain)
        .padding(.top, 6)
    }

    private func title(_ w: Workout) -> some View {
        let n = w.logs[w.index].sets.count
        return HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 7) {
                Text(w.exercise.name).font(.title2.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.8)
                HStack(spacing: 10) {
                    HStack(spacing: 5) {
                        ForEach(0..<w.dose.sets, id: \.self) { i in
                            Circle().strokeBorder(Color.white.opacity(i <= n ? 1 : 0.4), lineWidth: i < n ? 5 : 1.6).frame(width: 10, height: 10)
                        }
                    }
                    .accessibilityHidden(true)
                    Text("Satz \(w.setNumber) von \(w.dose.sets)\(w.state.level > 0 ? ", " + w.exercise.levels[w.state.level] : "")")
                        .font(.subheadline).foregroundStyle(Ink.soft).lineLimit(1).minimumScaleFactor(0.8)
                }
            }
            Spacer()
            Button { help = w.exercise } label: { GlassIcon(name: "questionmark", size: 15) }
                .buttonStyle(.plain)
                .accessibilityLabel("So geht die Übung")
        }
    }

    // MARK: Satz

    private func set(_ w: Workout) -> some View {
        let e = w.exercise
        return VStack(alignment: .leading, spacing: 0) {
            FigureView(id: e.id, moving: true, cropped: true, stage: true).frame(maxWidth: .infinity, minHeight: 130, maxHeight: 330).padding(.top, 14).padding(.bottom, 8)
            Spacer(minLength: 0)
            title(w)
            hint(w).padding(.top, 9)
            HStack(alignment: .top) {
                Stepper_(text: "\(w.reps)", label: e.kind == .hold ? "Sekunden" : e.note.contains("je Arm") ? "Mal je Arm" : "Wiederholungen",
                         minus: { w.reps = max(0, w.reps - (e.kind == .hold ? 5 : 1)) }, plus: { w.reps += e.kind == .hold ? 5 : 1 })
                Spacer()
                if e.kind == .weight {
                    Stepper_(text: Num.de(w.load), label: "kg \(e.note)", side: .trailing, minus: { w.load = max(e.step, w.load - e.step) }, plus: { w.load += e.step })
                }
            }
            .padding(.top, 8)
            Spacer(minLength: 16)
            if e.kind == .hold {
                Button("Los") { w.startHold() }.buttonStyle(SolidButton())
            } else {
                Button("Satz fertig") { w.completeSet(); beat += 1; keep(w) }.buttonStyle(SolidButton())
            }
            Button("Übung überspringen") { w.skip(); keep(w) }
                .font(.subheadline).foregroundStyle(Ink.soft).frame(maxWidth: .infinity, minHeight: 44).buttonStyle(RowButton()).padding(.vertical, 4)
        }
    }

    /// Was bei diesem Satz wichtig ist: offener Satz, Scheiben oder das letzte Mal
    private func hint(_ w: Workout) -> some View {
        let e = w.exercise
        let plates = e.kind == .weight && e.note == "pro Seite" ? Progression.plates(w.load) ?? [] : []
        let before = w.last[e.id]?.sets.map { "\($0.reps)" }.joined(separator: ", ")
        return VStack(alignment: .leading, spacing: 3) {
            if w.open {
                Label("So viele, wie sauber gehen", systemImage: "arrow.up").foregroundStyle(Ink.gain).font(.subheadline.weight(.semibold))
            } else if w.dose.light {
                Text("Heute locker, das ist so gewollt.").foregroundStyle(Ink.soft)
            }
            if !plates.isEmpty { Text("Scheiben: \(plates.map { Num.de($0) }.joined(separator: " + "))").foregroundStyle(Ink.soft) }
            if let before { Text("Letztes Mal: \(before)").foregroundStyle(Ink.soft) }
        }
        .font(.subheadline)
        .lineLimit(1)
        .minimumScaleFactor(0.8)
    }

    // MARK: Halten

    private func holding(_ w: Workout, _ until: Date) -> some View {
        TimelineView(.periodic(from: .now, by: 0.2)) { t in
            let left = max(0, Int(until.timeIntervalSince(t.date).rounded(.up)))
            VStack(alignment: .leading, spacing: 0) {
                FigureView(id: w.exercise.id, moving: true, cropped: true, stage: true).frame(maxWidth: .infinity, maxHeight: 220).padding(.top, 24)
                Spacer()
                Text(w.exercise.name).font(.title2.weight(.semibold))
                Text("\(left)").font(.tall(220)).lineLimit(1).minimumScaleFactor(0.5).frame(height: 190).padding(.leading, -6)
                    .contentTransition(.numericText(countsDown: true)).animation(.snappy, value: left)
                Spacer()
                Button("Stopp") { w.completeSet(max(0, w.reps - left)); keep(w) }.buttonStyle(SolidButton(quiet: true)).padding(.bottom, 52)
            }
            .onChange(of: left) { _, n in if n == 0 { ring(); w.completeSet(); beat += 1; keep(w) } }
        }
    }

    // MARK: Pause

    private func rest(_ w: Workout, _ until: Date) -> some View {
        TimelineView(.periodic(from: .now, by: 0.2)) { t in
            let left = Int(max(0, until.timeIntervalSince(t.date)).rounded(.up))
            VStack(alignment: .leading, spacing: 0) {
                Spacer()
                Text("Pause").font(.body.weight(.semibold))
                Text(Num.clock(left)).font(.tall(210)).tracking(-2).lineLimit(1).minimumScaleFactor(0.5).frame(height: 184).padding(.leading, -6)
                    .contentTransition(.numericText(countsDown: true)).animation(.snappy, value: left)
                    .accessibilityLabel("Noch \(left) Sekunden Pause")
                HStack {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Als Nächstes").font(.subheadline)
                        Text(w.exercise.name).font(.title3.weight(.semibold))
                        Text(next(w)).font(.subheadline)
                    }
                    Spacer()
                    FigureView(id: w.exercise.id, moving: true, weight: 4, cropped: true).frame(width: 96, height: 88)
                }
                .padding(.top, 34)
                Spacer()
                HStack(spacing: 12) {
                    Button("+30 s") { w.moreRest() }.buttonStyle(SolidButton(quiet: true)).frame(width: 118)
                    Button("Weiter") { w.endRest(); keep(w) }.buttonStyle(SolidButton())
                }
                .padding(.bottom, 52)
            }
            .shadow(color: .black.opacity(0.28), radius: 9)
            .onChange(of: left) { _, n in if n == 0 { ring(); beat += 1; w.endRest(); keep(w) } }
            .sensoryFeedback(.impact(weight: .light), trigger: left) { _, n in (1...3).contains(n) }
        }
    }

    private func next(_ w: Workout) -> String {
        var t = "Satz \(w.setNumber) von \(w.dose.sets)"
        if w.exercise.kind == .weight { t += ", " + Progression.loadText(w.exercise, w.load) }
        return t
    }

    private func ring() { AudioServicesPlaySystemSound(1013) }

    // MARK: Ende

    private func finish(_ w: Workout) -> some View {
        let out = w.outcomes(pain: pain)
        let up = out.filter(\.outcome.better).count
        return VStack(alignment: .leading, spacing: 0) {
            Text("Geschafft").font(.largeTitle.weight(.bold)).padding(.top, 20)
            HStack(spacing: 30) {
                Figures(value: "\(w.minutes)", label: w.minutes == 1 ? "Minute" : "Minuten")
                Figures(value: "\(w.setsDone)", label: "Sätze")
                Figures(value: "\(w.repsDone)", label: "Wiederholungen")
            }
            .padding(.top, 10)
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    if !w.shoulderMoves.isEmpty { shoulder(w).padding(.bottom, 26) }
                    Text(up == 0 ? "Beim nächsten Mal bleibt alles, wie es ist." : up == 1 ? "Bei einer Übung geht es hoch." : "Bei \(up) Übungen geht es hoch.")
                        .font(.title3.weight(.semibold)).padding(.bottom, 4)
                    ForEach(out, id: \.exercise.id) { o in
                        let first = w.logs.first { $0.id == o.exercise.id }.flatMap { Strength.milestone(store.data, $0) }
                        HStack(alignment: .firstTextBaseline, spacing: 14) {
                            Image(systemName: o.outcome.better ? "arrow.up" : "minus").font(.system(size: 14, weight: .bold))
                                .foregroundStyle(o.outcome.better ? Ink.gain : Ink.faint).frame(width: 18)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(o.exercise.name).font(.body.weight(.semibold))
                                if let first { Text(first).font(.subheadline.weight(.semibold)).foregroundStyle(Ink.gain) }
                                Text(o.outcome.message).font(.subheadline).foregroundStyle(Ink.soft).fixedSize(horizontal: false, vertical: true)
                            }
                            Spacer()
                        }
                        .padding(.vertical, 13)
                        Hairline(inset: 32)
                    }
                }
                .padding(.top, 26)
            }
            .scrollIndicators(.hidden)
            .padding(.top, 118)
            Button("Speichern") { save(w); beat += 1 }.buttonStyle(SolidButton()).padding(.vertical, 14)
        }
        .animation(.snappy, value: pain)
    }

    private func shoulder(_ w: Workout) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Hat die Schulter gezwickt?").font(.body.weight(.semibold))
            Text("Tipp an, wobei. Sonst lass es leer.").font(.subheadline).foregroundStyle(Ink.soft)
            HStack(spacing: 8) {
                ForEach(w.shoulderMoves) { e in
                    let on = pain.contains(e.id)
                    Button { if on { pain.remove(e.id) } else { pain.insert(e.id) } } label: {
                        Text(e.id == "triceps" ? "Trizeps" : e.name).font(.subheadline.weight(.semibold)).foregroundStyle(on ? .black : .white)
                            .padding(.horizontal, 16).frame(minHeight: 44).modifier(Pill(solid: on)).contentShape(.capsule)
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(on ? .isSelected : [])
                }
            }
        }
    }
}

/// Nach dem letzten Satz steigt der Punkt auf dem Berg
private struct Summit: View {
    var workout: Workout
    @Environment(AppStore.self) private var store
    @State private var risen = false
    @State private var flare = 0.0

    var body: some View {
        let before = Ascent.shape(store.data, today: store.today)
        GeometryReader { g in
            VStack(spacing: 0) {
                DawnView(shape: risen ? after : before, stars: Ascent.stars(store.data), top: 128, flare: flare).frame(height: 372)
                Spacer(minLength: 0)
            }
            .frame(width: g.size.width, height: g.size.height)
        }
        .sensoryFeedback(.success, trigger: risen)
        .task {
            try? await Task.sleep(for: .milliseconds(650))
            withAnimation(.spring(duration: 0.9, bounce: 0.35)) { risen = true }
            withAnimation(.easeOut(duration: 0.2)) { flare = 1 }
            withAnimation(.easeOut(duration: 1.6).delay(0.22)) { flare = 0 }
        }
        .accessibilityHidden(true)
    }

    private var after: Ascent.Shape {
        var d = store.data
        d.sessions.append(workout.session(pain: []))
        return Ascent.shape(d, today: store.today)
    }
}
