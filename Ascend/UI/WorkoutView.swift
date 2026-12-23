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
    let started: Date
    private(set) var states: [String: ExerciseState]
    private(set) var logs: [ExerciseLog]
    private(set) var index = 0
    private(set) var phase: Phase = .set
    var reps = 0
    var load = 0.0

    init(_ data: AppData, day: Day, focus: Focus, place: Place) {
        self.day = day
        self.focus = focus
        self.place = place
        list = Planner.exercises(data, focus, place)
        states = Dictionary(uniqueKeysWithValues: list.map { ($0.id, data.state($0.id)) })
        if let d = data.draft, d.day == day, d.focus == focus, d.place == place, d.logs.map(\.id) == list.map(\.id) {
            logs = d.logs
            index = min(d.index, list.count - 1)
            started = d.started
        } else {
            logs = list.map { ExerciseLog(id: $0.id, target: data.state($0.id).target, sets: []) }
            started = Date()
        }
        load_()
        if logs.allSatisfy({ l in l.sets.count >= Library.get(l.id).sets }) { phase = .finish }
    }

    var exercise: Exercise { list[index] }
    var state: ExerciseState { states[exercise.id]! }
    var setNumber: Int { min(exercise.sets, logs[index].sets.count + 1) }
    var draft: Draft { Draft(day: day, focus: focus, place: place, started: started, index: index, logs: logs) }

    private func load_() {
        reps = state.target
        load = logs[index].sets.last?.load ?? state.load
    }

    func progress(_ i: Int) -> Double { min(1, Double(logs[i].sets.count) / Double(list[i].sets)) }

    func startHold() { phase = .holding(Date().addingTimeInterval(Double(reps))) }

    func completeSet(_ done: Int? = nil) {
        logs[index].sets.append(SetLog(reps: done ?? reps, load: load, level: state.level))
        let e = exercise
        if logs[index].sets.count < e.sets {
            phase = .rest(Date().addingTimeInterval(Double(e.rest)), total: e.rest)
        } else if index + 1 < list.count {
            index += 1
            load_()
            phase = .rest(Date().addingTimeInterval(90), total: 90)
        } else {
            phase = .finish
        }
        if case let .rest(until, _) = phase {
            Notifier.rest(after: Int(until.timeIntervalSinceNow.rounded()), "\(exercise.name), Satz \(setNumber) von \(exercise.sets)")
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

    /// Rest der Übung überspringen
    func skip() {
        if index + 1 < list.count { index += 1; load_(); phase = .set } else { phase = .finish }
        Notifier.cancelRest()
    }

    var canUndo: Bool { logs.contains { !$0.sets.isEmpty } }
    var shoulderMoves: [Exercise] { list.enumerated().filter { $0.element.shoulder && !logs[$0.offset].sets.isEmpty }.map(\.element) }

    /// Neue Werte für das nächste Mal. pain: Übungen, bei denen die Schulter gezwickt hat.
    func outcomes(pain: Set<String>) -> [(exercise: Exercise, outcome: Progression.Outcome)] {
        list.enumerated().map { i, e in
            var l = logs[i]
            if e.shoulder { l.pain = pain.contains(e.id) }
            var s = states[e.id]!
            // Hast du beim Training mehr aufgelegt, zählt das
            if e.kind == .weight, let used = l.sets.last?.load, used != s.load { s.load = used }
            return (e, Progression.next(e, s, l))
        }
    }

    func session(pain: Set<String>) -> Session {
        var l = logs
        for i in l.indices where list[i].shoulder { l[i].pain = pain.contains(list[i].id) }
        return Session(day: day, focus: focus, place: place, minutes: max(1, Int(Date().timeIntervalSince(started) / 60)), logs: l.filter { !$0.sets.isEmpty })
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
                VStack(spacing: 0) {
                    top(w)
                    switch w.phase {
                    case .set: set(w)
                    case let .holding(until): holding(w, until)
                    case let .rest(until, total): rest(w, until, total)
                    case .finish: finish(w)
                    }
                }
                .padding(.horizontal, 24)
            }
        }
        .onAppear {
            if w == nil {
                let n = Workout(store.data, day: store.today, focus: focus, place: place)
                if let o = Demo.value("-open") {
                    if o == "workout-rest" { n.completeSet(); n.completeSet() }
                    if o == "workout-end" || o == "push-end" { while n.phase != .finish { n.completeSet(); if case .rest = n.phase { n.endRest() } } }
                    if o == "workout" { for _ in 0..<9 { n.completeSet(); n.endRest() } }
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
        HStack(spacing: 18) {
            Button { if w.canUndo { leaving = true } else { dismiss() } } label: {
                Image(systemName: "xmark").font(.system(size: 18, weight: .semibold)).frame(width: 44, height: 44, alignment: .leading).contentShape(.rect)
            }
            .accessibilityLabel("Beenden")
            HStack(spacing: 5) {
                ForEach(w.list.indices, id: \.self) { i in
                    GeometryReader { g in
                        Capsule().fill(Color.white.opacity(0.2))
                        Capsule().fill(.white).frame(width: g.size.width * w.progress(i))
                    }
                    .frame(height: 4)
                }
            }
            .animation(.snappy, value: w.logs)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Übung \(w.index + 1) von \(w.list.count)")
            Button { w.undo(); keep(w) } label: {
                Image(systemName: "arrow.uturn.backward").font(.system(size: 17, weight: .semibold)).frame(width: 44, height: 44, alignment: .trailing).contentShape(.rect)
            }
            .opacity(w.canUndo ? 1 : 0)
            .disabled(!w.canUndo)
            .accessibilityLabel("Letzten Satz zurücknehmen")
        }
        .buttonStyle(RowButton())
        .padding(.top, 6)
    }

    private func title(_ w: Workout) -> some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 2) {
                Text(w.exercise.name).font(.title2.weight(.semibold))
                Text("Satz \(w.setNumber) von \(w.exercise.sets)\(w.state.level > 0 ? ", " + w.exercise.levels[w.state.level] : "")").foregroundStyle(Ink.soft)
            }
            Spacer()
            Button { help = w.exercise } label: {
                Image(systemName: "questionmark").font(.system(size: 16, weight: .semibold)).frame(width: 44, height: 44).background(Ink.fill, in: .circle)
            }
            .buttonStyle(RowButton())
            .accessibilityLabel("So geht die Übung")
        }
    }

    // MARK: Satz

    private func set(_ w: Workout) -> some View {
        let e = w.exercise
        return VStack(alignment: .leading, spacing: 0) {
            FigureView(id: e.id, moving: true, cropped: true).frame(maxWidth: .infinity, maxHeight: 300).padding(.vertical, 14)
            Spacer(minLength: 0)
            title(w)
            HStack(alignment: .top) {
                Stepper_(text: "\(w.reps)", label: e.kind == .hold ? "Sekunden" : e.note.contains("je Arm") ? "Mal je Arm" : "Wiederholungen",
                         minus: { w.reps = max(0, w.reps - (e.kind == .hold ? 5 : 1)) }, plus: { w.reps += e.kind == .hold ? 5 : 1 })
                Spacer()
                if e.kind == .weight {
                    Stepper_(text: Num.de(w.load), label: "kg \(e.note)", minus: { w.load = max(e.step, w.load - e.step) }, plus: { w.load += e.step })
                }
            }
            .padding(.top, 18)
            if e.kind == .weight, e.note == "pro Seite", let p = Progression.plates(w.load), !p.isEmpty {
                Text("Scheiben: \(p.map { Num.de($0) }.joined(separator: " + "))").font(.subheadline).foregroundStyle(Ink.soft).padding(.top, 14)
            }
            Spacer(minLength: 18)
            if e.kind == .hold {
                Button("Los") { w.startHold() }.buttonStyle(SolidButton())
            } else {
                Button("Satz fertig") { w.completeSet(); beat += 1; keep(w) }.buttonStyle(SolidButton())
            }
            Button("Übung überspringen") { w.skip(); keep(w) }
                .font(.subheadline).foregroundStyle(Ink.soft).frame(maxWidth: .infinity, minHeight: 44).buttonStyle(RowButton()).padding(.vertical, 6)
        }
    }

    // MARK: Halten

    private func holding(_ w: Workout, _ until: Date) -> some View {
        TimelineView(.periodic(from: .now, by: 0.2)) { t in
            let left = max(0, Int(until.timeIntervalSince(t.date).rounded(.up)))
            VStack(alignment: .leading, spacing: 0) {
                FigureView(id: w.exercise.id, moving: true, cropped: true).frame(maxWidth: .infinity, maxHeight: 220).padding(.top, 24)
                Spacer()
                Text(w.exercise.name).font(.title2.weight(.semibold))
                Text("\(left)").font(.tall(220)).lineLimit(1).minimumScaleFactor(0.5).frame(height: 190).padding(.leading, -6)
                    .contentTransition(.numericText(countsDown: true)).animation(.snappy, value: left)
                Spacer()
                Button("Stopp") { w.completeSet(max(0, w.reps - left)); keep(w) }.buttonStyle(SolidButton(quiet: true)).padding(.bottom, 56)
            }
            .onChange(of: left) { _, n in if n == 0 { ring(); w.completeSet(); beat += 1; keep(w) } }
        }
    }

    // MARK: Pause

    private func rest(_ w: Workout, _ until: Date, _ total: Int) -> some View {
        TimelineView(.periodic(from: .now, by: 0.2)) { t in
            let exact = max(0, until.timeIntervalSince(t.date)), left = Int(exact.rounded(.up))
            VStack(alignment: .leading, spacing: 0) {
                Spacer()
                Text("Pause").foregroundStyle(Ink.soft)
                Text(Num.clock(left)).font(.tall(210)).tracking(-2).lineLimit(1).minimumScaleFactor(0.5).frame(height: 180).padding(.leading, -6)
                    .contentTransition(.numericText(countsDown: true)).animation(.snappy, value: left)
                    .accessibilityLabel("Noch \(left) Sekunden Pause")
                GeometryReader { g in
                    Capsule().fill(Color.white.opacity(0.2))
                    Capsule().fill(.white).frame(width: g.size.width * CGFloat(1 - exact / Double(max(1, total))))
                }
                .frame(height: 3).padding(.top, 24)
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Als Nächstes").font(.subheadline).foregroundStyle(Ink.soft)
                        Text(w.exercise.name).font(.body.weight(.semibold))
                        Text("Satz \(w.setNumber) von \(w.exercise.sets)\(w.exercise.kind == .weight ? ", " + Progression.loadText(w.exercise, w.load) : "")").font(.subheadline).foregroundStyle(Ink.soft)
                    }
                    Spacer()
                    FigureView(id: w.exercise.id, moving: true, weight: 4, cropped: true).frame(width: 92, height: 84)
                }
                .padding(.top, 32)
                Spacer()
                HStack(spacing: 12) {
                    Button("+30 s") { w.moreRest() }.buttonStyle(SolidButton(quiet: true)).frame(width: 118)
                    Button("Weiter") { w.endRest(); keep(w) }.buttonStyle(SolidButton())
                }
                .padding(.bottom, 56)
            }
            .onChange(of: left) { _, n in if n == 0 { ring(); beat += 1; w.endRest(); keep(w) } }
        }
    }

    private func ring() { AudioServicesPlaySystemSound(1013) }

    // MARK: Ende

    private func finish(_ w: Workout) -> some View {
        let out = w.outcomes(pain: pain)
        let up = out.filter(\.outcome.better).count
        return VStack(alignment: .leading, spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Text("Geschafft").font(.largeTitle.weight(.bold)).padding(.top, 22)
                    Text(up == 0 ? "Nächstes Mal bleibt alles, wie es ist." : up == 1 ? "Bei einer Übung geht es nächstes Mal hoch." : "Bei \(up) Übungen geht es nächstes Mal hoch.")
                        .foregroundStyle(Ink.soft).padding(.top, 4)
                    if !w.shoulderMoves.isEmpty {
                        VStack(alignment: .leading, spacing: 12) {
                            Text("Hat die Schulter gezwickt?").font(.body.weight(.semibold))
                            Text("Tipp an, wobei. Sonst lass es leer.").font(.subheadline).foregroundStyle(Ink.soft)
                            HStack(spacing: 8) {
                                ForEach(w.shoulderMoves) { e in
                                    let on = pain.contains(e.id)
                                    Button { if on { pain.remove(e.id) } else { pain.insert(e.id) } } label: {
                                        Text(e.id == "triceps" ? "Trizeps" : e.name).font(.subheadline.weight(.semibold)).foregroundStyle(on ? .black : .white)
                                            .padding(.horizontal, 16).frame(minHeight: 44).background(on ? Color.white : Ink.fill, in: .capsule)
                                    }
                                    .buttonStyle(RowButton())
                                    .accessibilityAddTraits(on ? .isSelected : [])
                                }
                            }
                        }
                        .padding(.top, 28)
                    }
                    VStack(spacing: 0) {
                        ForEach(out, id: \.exercise.id) { o in
                            HStack(alignment: .firstTextBaseline, spacing: 14) {
                                Image(systemName: o.outcome.better ? "arrow.up" : "minus").font(.system(size: 14, weight: .bold))
                                    .foregroundStyle(o.outcome.better ? Ink.gain : Ink.faint).frame(width: 18)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(o.exercise.name).font(.body.weight(.semibold))
                                    Text(o.outcome.message).font(.subheadline).foregroundStyle(Ink.soft).fixedSize(horizontal: false, vertical: true)
                                }
                                Spacer()
                            }
                            .padding(.vertical, 13)
                            Hairline(inset: 32)
                        }
                    }
                    .padding(.top, 22)
                }
            }
            .scrollIndicators(.hidden)
            Button("Speichern") { save(w); beat += 1 }.buttonStyle(SolidButton()).padding(.vertical, 14)
        }
        .animation(.snappy, value: pain)
    }
}
