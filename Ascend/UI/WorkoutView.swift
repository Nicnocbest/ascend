import AudioToolbox
import SwiftUI
import UIKit

/// Maße, die sich nach dem iPhone richten
private struct Room {
    /// Rand bis unter Uhrzeit und Insel
    var edge: CGFloat
    /// Platz zwischen den Rändern
    var high: CGFloat

    var tight: Bool { high < 700 }
    /// So viel Himmel bleibt am Ende unter der Kopfzeile
    var sky: CGFloat { tight ? 172 : 244 }
    /// Berg am Ende: bis hierhin reicht er, und hier liegt der Gipfel
    var scene: CGFloat { edge + 50 + sky }
    var summit: CGFloat { edge + (tight ? 92 : 106) }
}

struct WorkoutView: View {
    var focus: Focus
    var place: Place
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var calm
    @State private var w: Workout?
    @State private var help: Exercise?
    @State private var leaving = false
    @State private var pain: Set<String> = []
    @State private var beat = 0
    /// Läuft gerade das Aufwärmen
    @State private var warm: [Warmup.Step] = []
    /// Oft übersprungen: Dann steht es nur noch als kleiner Knopf da
    @State private var offer: [Warmup.Step] = []
    /// So oft stand schon da, dass Nicken reicht
    @State private var hints = Demo.isOn ? 0 : UserDefaults.standard.integer(forKey: "nodHints")
    private let nod = NodService.shared

    var body: some View {
        GeometryReader { screen in
            let room = Room(edge: screen.safeAreaInsets.top, high: screen.size.height)
            ZStack {
                Color.black.ignoresSafeArea()
                if !warm.isEmpty {
                    WarmupView(steps: warm, close: { dismiss() }, done: warmed)
                        .transition(calm ? AnyTransition.opacity : AnyTransition.move(edge: .leading).combined(with: .opacity))
                } else if let w {
                    if case let .rest(until, total) = w.phase {
                        Sunrise(until: until, total: total).ignoresSafeArea().transition(.opacity)
                    }
                    if w.phase == .finish {
                        Summit(workout: w, top: room.summit, height: room.scene).ignoresSafeArea().transition(.opacity)
                    }
                    VStack(spacing: 0) {
                        top(w)
                        switch w.phase {
                        case .set: set(w, room).transition(.opacity)
                        case let .holding(until): holding(w, until, room).transition(.opacity)
                        case let .rest(until, _): rest(w, until).transition(.opacity)
                        case .finish: finish(w, room).transition(.opacity)
                        }
                    }
                    .padding(.horizontal, 24)
                }
            }
            .animation(.easeInOut(duration: 0.3), value: w?.phase)
            .animation(.easeInOut(duration: 0.45), value: warm.isEmpty)
        }
        .background(.black)
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .onAppear {
            if w == nil { w = begin(); prepare() }
            store.training = true
            PostureService.shared.hold(true)
            CoachService.shared.begin()
            nod.begin()
            UIApplication.shared.isIdleTimerDisabled = true
            if !Demo.isOn { Task { _ = await Notifier.allow() } }
        }
        .onDisappear { store.training = false; nod.end(); PostureService.shared.hold(false); CoachService.shared.end(); UIApplication.shared.isIdleTimerDisabled = false; Notifier.cancelRest() }
        .onChange(of: warm.isEmpty ? w.map(Coach.Beat.init) : nil, initial: true) { if warm.isEmpty, let w { CoachService.shared.follow(w); nod.follow(w) } }
        .onChange(of: nod.noted) { if nod.noted != nil { beat += 1; learn(2) } }
        .sheet(item: $help, onDismiss: refresh) { ExerciseView(exercise: $0, focus: focus, place: place) }
        .sensoryFeedback(.success, trigger: beat)
        .confirmationDialog("Training beenden?", isPresented: $leaving, titleVisibility: .visible) {
            Button("Später weitermachen") { if let w { store.update { $0.draft = w.draft } }; dismiss() }
            Button("Bis hier speichern") { w.map(save) }
            Button("Verwerfen", role: .destructive) { store.update { $0.draft = nil }; dismiss() }
        }
    }

    private func begin() -> Workout {
        // Nachts geht das Training vom Abend weiter, und auch ein neues zählt bis sieben Uhr noch dazu
        let old = store.data.draft.flatMap { $0.runs(on: store.today) && $0.focus == focus && $0.place == place ? $0 : nil }
        let n = Workout(store.data, day: old?.day ?? store.trainDay, focus: focus, place: place)
        if let o = Demo.value("-open") {
            if o == "workout-rest" { n.completeSet(); n.endRest(); n.completeSet(); n.hurry(Double(Demo.value("-late") ?? "0") ?? 0) }
            if o == "workout-end" || o == "push-end" { while n.phase != .finish { n.completeSet(); n.endRest() } }
            if o == "workout" { for _ in 0..<(Int(Demo.value("-sets") ?? "9") ?? 9) { n.completeSet(); n.endRest() } }
        }
        n.onRest = { seconds, next in Notifier.rest(after: seconds, next) }
        n.onRestEnd = { Notifier.cancelRest() }
        return n
    }

    /// Nur vor dem ersten Satz. Ein angefangenes Training geht ohne weiter, und für die Bilder gibt es das nur mit -warm.
    private func prepare() {
        let begun = store.data.draft.map { $0.runs(on: store.today) && $0.focus == focus && $0.place == place } ?? false
        guard let w, !begun, !w.hasSets, !Demo.isOn || Demo.value("-warm") != nil else { return }
        let steps = Warmup.steps(store.data, focus, list: w.list, doses: w.doses)
        if Warmup.quiet(store.data) { offer = steps } else { warm = steps }
    }

    private func warmed(_ done: Bool) {
        store.update { Warmup.note(&$0, done: done) }
        warm = []
        offer = []
    }

    /// In der Erklärung lassen sich Ziel, Gewicht und Übung ändern. Das gilt dann sofort.
    private func refresh() {
        guard let w else { return }
        withAnimation(.snappy) { w.refresh(store.data) }
        if w.hasSets { keep(w) }
    }

    private func keep(_ w: Workout) { store.update { $0.draft = w.draft } }

    /// Nach ein paar Sätzen kennst du es, dann steht nur noch „Satz fertig“ da
    private func learn(_ n: Int) {
        guard nod.ready, hints < 6 else { return }
        hints += n
        UserDefaults.standard.set(hints, forKey: "nodHints")
    }

    private func save(_ w: Workout) {
        let s = w.session(pain: pain)
        guard !s.logs.isEmpty else { store.update { $0.draft = nil }; dismiss(); return }
        store.finish(s, w.next(pain: pain))
        dismiss()
    }

    // MARK: Kopfzeile

    private func top(_ w: Workout) -> some View {
        HStack(spacing: 14) {
            Button { if w.hasSets { leaving = true } else { dismiss() } } label: { GlassIcon(name: "xmark", size: 15) }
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
            if w.phase != .finish { CoachButton() }
            if !offer.isEmpty, !w.canUndo {
                Button { warm = offer } label: { GlassLabel(text: "Aufwärmen", icon: "figure.cooldown") }
            } else {
                Button { w.undo(); keep(w) } label: { GlassIcon(name: "arrow.uturn.backward", size: 15) }
                    .opacity(w.canUndo ? 1 : 0)
                    .disabled(!w.canUndo)
                    .accessibilityLabel("Einen Schritt zurück")
            }
        }
        .buttonStyle(.plain)
        .padding(.top, 6)
    }

    private func title(_ w: Workout) -> some View {
        let n = w.logs[w.index].sets.count, levels = w.exercise.levels, level = w.state.level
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
                    Text("Satz \(w.setNumber) von \(w.dose.sets)\(level > 0 && level < levels.count ? ", " + levels[level] : "")")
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

    private func set(_ w: Workout, _ room: Room) -> some View {
        let e = w.exercise, digits: CGFloat = room.tight ? 74 : 100
        // Fragt sie gerade, steht die Frage über der Zahl, um die es geht. Der Rest tritt zurück, verrutschen darf dabei nichts.
        let ask = nod.ask.flatMap { $0.kind == .go ? nil : $0.kind }, dim = ask == nil ? 1.0 : 0
        return VStack(alignment: .leading, spacing: 0) {
            FigureView(id: e.id, moving: true, cropped: true, stage: true)
                .frame(maxWidth: .infinity, minHeight: 104, maxHeight: 330).padding(.top, room.tight ? 6 : 14).padding(.bottom, room.tight ? 4 : 8)
                .opacity(ask == nil ? 1 : 0.3)
            Spacer(minLength: 0)
            VStack(alignment: .leading, spacing: 9) {
                title(w)
                hint(w, room)
            }
            .opacity(dim)
            .overlay(alignment: .bottomLeading) {
                if let ask {
                    Text(ask == .more ? "Mehr?" : "Geschafft?").font(.tall(digits)).lineLimit(1).minimumScaleFactor(0.6).fixedSize(horizontal: false, vertical: true)
                        .offset(y: digits * 0.14).accessibilityAddTraits(.isHeader).transition(.opacity)
                }
            }
            HStack(alignment: .top) {
                Stepper_(text: "\(w.reps)", label: e.kind == .hold ? "Sekunden" : e.note.contains("je Arm") ? "Mal je Arm" : "Wiederholungen", size: digits,
                         minus: { w.reps = e.kind == .hold ? max(5, w.reps - 5) : max(0, w.reps - 1) }, plus: { w.reps += e.kind == .hold ? 5 : 1 })
                Spacer()
                if e.kind == .weight {
                    Stepper_(text: Num.de(w.load), label: "kg \(e.note)", size: digits, side: .trailing, minus: { w.load = Progression.nudge(e, w.load, up: false) }, plus: { w.load = Progression.nudge(e, w.load, up: true) }).opacity(dim)
                }
            }
            .overlay(alignment: .topTrailing) { if let ask { NodHelp(kind: ask).frame(height: digits * 1.19).transition(.opacity) } }
            .padding(.top, room.tight ? 4 : 8)
            Spacer(minLength: room.tight ? 10 : 16)
            if e.kind == .hold {
                Button { w.startHold(); learn(1) } label: { press("Los", "Oder nick") }.buttonStyle(SolidButton()).accessibilityLabel("Los")
            } else {
                Button { learn(1); w.completeSet(); beat += 1; keep(w) } label: { press("Satz fertig", ask == nil ? "Oder nick zweimal" : "Oder nick einmal") }.buttonStyle(SolidButton()).accessibilityLabel("Satz fertig")
            }
            Button("Übung überspringen") { w.skip(); keep(w) }
                .font(.subheadline).foregroundStyle(Ink.soft).frame(maxWidth: .infinity, minHeight: 44).buttonStyle(RowButton()).padding(.vertical, room.tight ? 0 : 4)
        }
        .animation(.easeInOut(duration: 0.25), value: ask)
        .animation(.easeInOut(duration: 0.3), value: nod.ready)
    }

    /// Die ersten Male steht im Knopf, dass es auch ohne geht
    private func press(_ title: String, _ also: String) -> some View {
        VStack(spacing: 0) {
            Text(title)
            if nod.ready, hints < 6 { Text(also).font(.caption.weight(.medium)).opacity(0.55).contentTransition(.opacity).transition(.opacity) }
        }
    }

    /// "Letztes Mal: 8, 8, 7". War es ein anderes Gewicht oder eine andere Stufe, steht das dabei.
    private func before(_ w: Workout) -> String? {
        let e = w.exercise
        guard let l = w.last[e.id], let s = l.sets.last else { return nil }
        var t = "Letztes Mal"
        if e.kind == .weight {
            if abs(s.load - w.load) > 0.01 { t += " mit \(Num.with(s.load, "kg"))" }
        } else if s.level != w.state.level, e.levels.indices.contains(s.level) {
            t += ", \(e.levels[s.level])"
        }
        return t + ": " + l.sets.map { "\($0.reps)" }.joined(separator: ", ")
    }

    /// Was bei diesem Satz wichtig ist: offener Satz, Scheiben oder das letzte Mal
    private func hint(_ w: Workout, _ room: Room) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            if w.open {
                Label("So viele, wie sauber gehen", systemImage: "arrow.up").foregroundStyle(Ink.gain).font(.subheadline.weight(.semibold))
            } else if w.dose.light {
                Text("Heute locker, das ist so gewollt.").foregroundStyle(Ink.soft)
            }
            if let n = w.extra[w.exercise.id] { Text(Posture.why(n)).foregroundStyle(Ink.soft) }
            if w.exercise.kind == .weight { rack(w, room) }
            if let t = before(w) { Text(t).foregroundStyle(Ink.soft) }
        }
        .font(.subheadline)
        .lineLimit(1)
        .minimumScaleFactor(0.8)
    }

    /// Die Scheiben. Beim ersten Satz nach einer anderen Übung rutscht um, was sich ändert, und steht als Satz darunter.
    private func rack(_ w: Workout, _ room: Room) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Plates(exercise: w.exercise, load: w.load, from: w.loaded, tall: room.tight ? 40 : 48).id(w.exercise.id)
            if let change = w.change { Text(change).font(.subheadline.weight(.semibold)).fixedSize(horizontal: false, vertical: true).lineLimit(2) }
        }
        .padding(.vertical, 4)
    }

    // MARK: Halten

    private func holding(_ w: Workout, _ until: Date, _ room: Room) -> some View {
        TimelineView(.periodic(from: .now, by: 0.2)) { t in
            let left = max(0, Int(until.timeIntervalSince(t.date).rounded(.up)))
            VStack(alignment: .leading, spacing: 0) {
                FigureView(id: w.exercise.id, moving: true, cropped: true, stage: true).frame(maxWidth: .infinity, maxHeight: 220).padding(.top, room.tight ? 8 : 24)
                Spacer()
                Text(w.exercise.name).font(.title2.weight(.semibold))
                Text("\(left)").font(.tall(220)).lineLimit(1).minimumScaleFactor(0.5).frame(height: 190).padding(.leading, -6)
                    .contentTransition(.numericText(countsDown: true)).animation(.snappy, value: left)
                Spacer()
                Button("Stopp") { w.completeSet(max(0, w.reps - left)); keep(w) }.buttonStyle(SolidButton(quiet: true)).padding(.bottom, room.tight ? 44 : 52)
            }
            .onChange(of: left) { _, n in
                guard n == 0, case .holding = w.phase else { return }
                ring(until)
                w.completeSet()
                beat += 1
                keep(w)
            }
        }
    }

    // MARK: Pause

    private func rest(_ w: Workout, _ until: Date) -> some View {
        TimelineView(.periodic(from: .now, by: 0.2)) { t in
            let left = Int(max(0, until.timeIntervalSince(t.date)).rounded(.up))
            VStack(alignment: .leading, spacing: 0) {
                Spacer()
                RestTitle(noted: nod.noted.flatMap { t.date.timeIntervalSince($0.at) < (Demo.isOn ? 900 : 2.8) ? $0 : nil }, asks: nod.ask?.kind == .go).modifier(Readable())
                Text(Num.clock(left)).font(.tall(210)).tracking(-2).lineLimit(1).minimumScaleFactor(0.5).frame(height: 184).padding(.leading, -6)
                    .contentTransition(.numericText(countsDown: true)).animation(.snappy, value: left)
                    .shadow(color: .black.opacity(0.26), radius: 12)
                    .accessibilityLabel("Noch \(left) Sekunden Pause")
                HStack {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Als Nächstes").font(.subheadline.weight(.medium))
                        Text(w.exercise.name).font(.title3.weight(.semibold))
                        Text(next(w)).font(.subheadline.weight(.medium))
                    }
                    Spacer()
                    FigureView(id: w.exercise.id, moving: true, weight: 4, cropped: true).frame(width: 96, height: 88)
                }
                .modifier(Readable())
                .padding(.top, 34)
                Spacer()
                HStack(spacing: 12) {
                    Button("+30 s") { w.moreRest() }.buttonStyle(SolidButton(quiet: true)).frame(width: 118)
                    Button("Weiter") { w.endRest(); keep(w) }.buttonStyle(SolidButton())
                }
                .padding(.bottom, 52)
            }
            .onChange(of: left) { _, n in
                guard n == 0, case .rest = w.phase else { return }
                ring(until)
                beat += 1
                w.endRest()
                keep(w)
            }
            .sensoryFeedback(.impact(weight: .light), trigger: left) { _, n in (1...3).contains(n) }
        }
    }

    private func next(_ w: Workout) -> String {
        var t = "Satz \(w.setNumber) von \(w.dose.sets)"
        if w.exercise.kind == .weight { t += ", " + Progression.loadText(w.exercise, w.load) }
        return t
    }

    /// Kein Ton, wenn du erst lange nach dem Ende zurückkommst. Da hat sich schon die Mitteilung gemeldet.
    private func ring(_ end: Date) {
        if end.timeIntervalSinceNow > -2 { AudioServicesPlaySystemSound(1013) }
    }

    // MARK: Ende

    private func finish(_ w: Workout, _ room: Room) -> some View {
        let out = w.outcomes(pain: pain)
        let up = out.filter(\.outcome.better).count, records = w.records(pain: pain)
        return VStack(alignment: .leading, spacing: 0) {
            // Oben Himmel und Berg, alles andere steht darunter im Schwarzen
            VStack(alignment: .leading, spacing: 0) {
                Text(w.hasSets ? "Geschafft" : "Heute nichts gemacht").font(.largeTitle.weight(.bold)).lineLimit(1).minimumScaleFactor(0.7)
                // Schmal, damit die Zeile nie an den Grat stößt
                if let t = w.climbed(pain: pain) {
                    Text(t).font(.subheadline.weight(.medium)).foregroundStyle(.white.opacity(0.85)).lineLimit(1).minimumScaleFactor(0.7).frame(maxWidth: 236, alignment: .leading)
                }
            }
            .padding(.top, 20)
            .frame(maxWidth: .infinity, alignment: .leading)
            .frame(height: room.sky, alignment: .top)
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    if !records.isEmpty { NewRecords(records: records).padding(.bottom, 28) }
                    if w.hasSets {
                        HStack(alignment: .top, spacing: 32) {
                            Figures(value: "\(w.minutes)", label: w.minutes == 1 ? "Minute" : "Minuten")
                            Figures(value: "\(w.setsDone)", label: w.setsDone == 1 ? "Satz" : "Sätze")
                            Figures(value: "\(w.repsDone)", label: "Wiederholungen")
                        }
                        .padding(.bottom, 26)
                    }
                    if !w.shoulderMoves.isEmpty { shoulder(w).padding(.bottom, 28) }
                    Text(up == 0 ? "Beim nächsten Mal bleibt alles, wie es ist." : up == 1 ? "Bei einer Übung geht es hoch." : "Bei \(up) Übungen geht es hoch.")
                        .font(.title3.weight(.semibold)).padding(.bottom, 4).fixedSize(horizontal: false, vertical: true)
                    ForEach(out, id: \.exercise.id) { o in
                        result(o.exercise, o.outcome)
                        if o.exercise != out.last?.exercise { Hairline(inset: 32) }
                    }
                }
                .padding(.top, 14)
                .padding(.bottom, 18)
            }
            .scrollIndicators(.hidden)
            .mask {
                VStack(spacing: 0) {
                    LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom).frame(height: 14)
                    Color.black
                    LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom).frame(height: 18)
                }
            }
            Button(w.hasSets ? "Speichern" : "Schließen") { save(w); beat += 1 }.buttonStyle(SolidButton()).padding(.top, 4).padding(.bottom, 14)
        }
        .animation(.snappy, value: pain)
    }

    private func result(_ e: Exercise, _ o: Progression.Outcome) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 14) {
            Image(systemName: o.better ? "arrow.up" : "minus").font(.system(size: 14, weight: .bold))
                .foregroundStyle(o.better ? Ink.gain : Ink.faint).frame(width: 18)
            VStack(alignment: .leading, spacing: 1) {
                Text(e.name).font(.body.weight(.semibold))
                Text(o.message).font(.subheadline).foregroundStyle(Ink.soft).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 13)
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

/// Neben der Zahl, solange sie fragt: was Nicken heißt und was Kopfschütteln
private struct NodHelp: View {
    var kind: NodFlow.Ask.Kind

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            line("arrow.up.and.down", kind == .more ? "Nicken: noch eine" : "Nicken: ja")
            line("arrow.left.and.right", kind == .more ? "Kopfschütteln: nein" : "Kopfschütteln: weniger")
        }
        .accessibilityElement(children: .combine)
    }

    private func line(_ icon: String, _ text: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: icon).font(.system(size: 14, weight: .semibold)).frame(width: 20)
            Text(text).font(.subheadline.weight(.medium)).lineLimit(1).minimumScaleFactor(0.7)
        }
    }
}

/// Über der Uhr in der Pause: kurz, was gerade eingetragen wurde, dann „Pause“
private struct RestTitle: View {
    var noted: NodService.Noted?
    /// Sie fragt, ob es weitergehen soll
    var asks: Bool
    @State private var drawn = false

    var body: some View {
        // Den Platz hält immer „Pause“, sonst rutscht die Uhr darunter
        Text("Pause").font(.body.weight(.semibold)).opacity(asks || noted != nil ? 0 : 1).overlay(alignment: .bottomLeading) {
            Group {
                if asks {
                    Text("Weiter? Dann nick.").transition(.opacity)
                } else if let noted {
                    HStack(spacing: 9) {
                        Image(systemName: "checkmark").scaleEffect(drawn ? 1 : 0.2).opacity(drawn ? 1 : 0)
                        Text("\(noted.count) Mal notiert")
                    }
                    .accessibilityElement(children: .combine)
                    .transition(.opacity)
                    .onAppear { withAnimation(.spring(duration: 0.5, bounce: 0.5).delay(0.15)) { drawn = true } }
                }
            }
            .font(.title2.weight(.bold))
            .fixedSize()
        }
        .animation(.easeInOut(duration: 0.25), value: asks)
        .animation(.easeInOut(duration: 0.35), value: noted == nil)
    }
}

/// Hält weiße Schrift auch im hellen Streifen lesbar
struct Readable: ViewModifier {
    func body(content: Content) -> some View {
        content
            .shadow(color: .black.opacity(0.45), radius: 2.5)
            .shadow(color: .black.opacity(0.35), radius: 11)
    }
}

/// Nach dem letzten Satz steigt der Punkt auf dem Berg
private struct Summit: View {
    var workout: Workout
    var top: CGFloat
    var height: CGFloat
    @Environment(AppStore.self) private var store
    @State private var risen = false
    @State private var flare = 0.0

    var body: some View {
        let before = Ascent.shape(store.data, today: store.today)
        GeometryReader { g in
            DawnView(shape: risen ? after : before, stars: Ascent.stars(store.data), top: Double(top), flare: flare, quiet: [CGRect(x: 12, y: top - 42, width: 256, height: 74)])
                .frame(width: g.size.width, height: height)
        }
        .sensoryFeedback(.success, trigger: risen)
        .task {
            guard workout.hasSets else { return }
            try? await Task.sleep(for: .milliseconds(650))
            guard !Task.isCancelled else { return }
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

/// Schaltet die Stimme mitten im Training an und aus
struct CoachButton: View {
    private let coach = CoachService.shared

    var body: some View {
        Button { coach.toggle() } label: { GlassIcon(name: coach.speaks ? "speaker.wave.2.fill" : "speaker.slash.fill", size: 14) }
            .buttonStyle(.plain)
            .sensoryFeedback(.selection, trigger: coach.speaks)
            .accessibilityLabel("Stimme")
            .accessibilityValue(coach.speaks ? "an" : "aus")
    }
}
