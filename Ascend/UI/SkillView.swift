import AudioToolbox
import SwiftUI

/// Zeile auf der Startseite: jeden Tag üben
struct SkillRow: View {
    @Environment(AppStore.self) private var store
    @State private var open = Demo.value("-open") == "skill-row"

    var body: some View {
        let s = store.skill, done = Skill.done(s, on: store.today), rest = Skill.resting(s, store.today)
        Button { open = true } label: {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Handstand üben").font(.body.weight(.semibold))
                    Text(line(s, done, rest)).font(.subheadline).foregroundStyle(Ink.soft).lineLimit(1).minimumScaleFactor(0.8)
                }
                Spacer(minLength: 12)
                if rest { Image(systemName: "chevron.right").font(.system(size: 14, weight: .semibold)).foregroundStyle(Ink.faint) } else { Tick(done: done) }
            }
            .frame(minHeight: 72)
        }
        .buttonStyle(RowButton())
        .accessibilityValue(done ? "Erledigt" : "Offen")
        .sheet(isPresented: $open) { SkillView() }
    }

    private func line(_ s: SkillState, _ done: Bool, _ rest: Bool) -> String {
        if done { let n = Skill.streak(s, on: store.today); return n > 1 ? "Geschafft, \(n) Tage am Stück" : "Geschafft" }
        if rest { return "Pause, bis nichts mehr zwickt" }
        return "\(Skill.minutes(store.skillToday)) Minuten, " + store.skillToday.moves.map(\.track.title).joined(separator: " und ")
    }
}

/// Auf der Trainingsseite: die drei Wege mit der Stufe, auf der du stehst
struct SkillCard: View {
    @Environment(AppStore.self) private var store
    @State private var open = Demo.value("-open")?.hasPrefix("skill") == true && Demo.value("-open") != "skill-row"

    var body: some View {
        let s = store.skill
        Button { open = true } label: {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Text("Handstand und Hebel").font(.title2.weight(.semibold))
                    Spacer(minLength: 8)
                    if Skill.done(s, on: store.today) { Tick(done: true) } else { Image(systemName: "chevron.right").font(.system(size: 14, weight: .semibold)).foregroundStyle(Ink.faint) }
                }
                Text("Jeden Tag ein paar Minuten").font(.subheadline).foregroundStyle(Ink.soft).padding(.top, 2)
                ForEach(Track.allCases) { t in
                    VStack(alignment: .leading, spacing: 7) {
                        HStack(alignment: .firstTextBaseline) {
                            Text(t.title).font(.subheadline.weight(.semibold))
                            Spacer(minLength: 8)
                            Text(Skill.current(s, t).name).font(.subheadline).foregroundStyle(Ink.soft).lineLimit(1).minimumScaleFactor(0.75)
                        }
                        SkillSteps(track: t, state: s)
                    }
                    .padding(.top, 16)
                }
            }
            .contentShape(.rect)
        }
        .buttonStyle(RowButton())
        .accessibilityElement(children: .combine)
        .sheet(isPresented: $open) { SkillView() }
    }
}

/// Ein Strich pro Stufe: geschafft, dran, offen
struct SkillSteps: View {
    var track: Track
    var state: SkillState

    var body: some View {
        let now = Skill.level(state, track), end = Skill.finished(state, track)
        HStack(spacing: 4) {
            ForEach(Skill.moves(track).indices, id: \.self) { i in
                Capsule().fill(i < now || end ? Color.white : i == now ? Ink.gain : Ink.line).frame(height: 4)
            }
        }
        .accessibilityHidden(true)
    }
}

/// Heute, und der ganze Weg bis zum Zieltag
struct SkillView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var run = false
    @State private var detail: Move?

    var body: some View {
        let s = store.skill, t = store.skillToday, rest = Skill.resting(s, store.today), done = Skill.done(s, on: store.today)
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Text(rest ? "Heute Pause" : done ? "Heute geschafft" : "Heute").font(.title.weight(.bold))
                    Text(rest ? "Am \((s.rest ?? store.today).dayMonth) geht es leichter weiter. Tut es dann immer noch weh, lass es anschauen." : done ? "Morgen geht es weiter." : "\(Skill.minutes(t)) Minuten. \(t.note).")
                        .foregroundStyle(Ink.soft).padding(.top, 4).fixedSize(horizontal: false, vertical: true)
                    if rest {
                        Button("Zwickt nicht mehr") { store.skill { $0.rest = nil } }.buttonStyle(SolidButton(quiet: true)).padding(.top, 16)
                    } else {
                        VStack(spacing: 0) {
                            ForEach(t.moves, id: \.move.id) { x in
                                Button { detail = x.move } label: { row(x.move) }.buttonStyle(RowButton())
                                if x.move.id != t.moves.last?.move.id { Hairline(inset: 76) }
                            }
                        }
                        .padding(.top, 10)
                        Button(done ? "Nochmal üben" : "Los geht’s") { run = true }.buttonStyle(SolidButton(quiet: done)).padding(.top, 14)
                    }
                    ForEach(Track.allCases) { way($0, s).padding(.top, 38) }
                    Text("Bis August ist der Handstand-Push-up an der Wand gut drin, wenn du dranbleibst. Frei stehend und aus dem Elbow Lever heraus ist es richtig schwer, das kann auch länger dauern.")
                        .font(.footnote).foregroundStyle(Ink.soft).padding(.top, 30).fixedSize(horizontal: false, vertical: true)
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 40)
            }
            .scrollIndicators(.hidden)
            .modifier(DemoScroll())
            .background(.black)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Fertig") { dismiss() } } }
            .toolbarBackground(.hidden, for: .navigationBar)
        }
        .sheet(item: $detail) { MoveView(move: $0) }
        .fullScreenCover(isPresented: $run) { SkillRun(today: t) }
        .onAppear {
            if Demo.value("-open")?.hasPrefix("skill-run") == true { run = true }
            if Demo.value("-open") == "skill-move" { detail = Skill.move("elFull") }
        }
    }

    private func row(_ m: Move) -> some View {
        HStack(spacing: 16) {
            FigureView(id: m.id, weight: 4, cropped: true).frame(width: 60, height: 60)
            Text(m.name).font(.body.weight(.semibold)).lineLimit(2).minimumScaleFactor(0.8).multilineTextAlignment(.leading)
            Spacer(minLength: 8)
            Text(m.dose).font(.tall(29)).lineLimit(1)
        }
        .frame(minHeight: 80)
        .accessibilityElement(children: .combine)
    }

    /// Alle Stufen. Tippen zeigt, wie es geht, lange tippen setzt dich dorthin.
    private func way(_ t: Track, _ s: SkillState) -> some View {
        let now = Skill.level(s, t), end = Skill.finished(s, t)
        return VStack(alignment: .leading, spacing: 0) {
            Section_(title: t.title)
            Text(t.goal).font(.subheadline).foregroundStyle(Ink.soft).padding(.top, 2).padding(.bottom, 8)
            ForEach(Array(Skill.moves(t).enumerated()), id: \.element.id) { i, m in
                let past = i < now || end, on = i == now && !end
                HStack(spacing: 14) {
                    Button { detail = m } label: {
                        HStack(spacing: 14) {
                            ZStack {
                                Circle().fill(past ? Color.white : on ? Ink.gain : Color.clear)
                                Circle().strokeBorder(past || on ? Color.clear : Ink.faint, lineWidth: 1.5)
                                if past { Image(systemName: "checkmark").font(.system(size: 11, weight: .bold)).foregroundStyle(.black) }
                            }
                            .frame(width: 24, height: 24)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(m.name).font(.body.weight(on ? .semibold : .regular)).foregroundStyle(past || on ? .white : Ink.soft).multilineTextAlignment(.leading)
                                Text(note(s, t, i, m, past, on)).font(.footnote).foregroundStyle(Ink.soft)
                            }
                            Spacer(minLength: 0)
                        }
                        .frame(minHeight: 58)
                    }
                    .buttonStyle(RowButton())
                    if on, i + 1 < Skill.moves(t).count {
                        Button("Kann ich") { withAnimation(.snappy) { store.skill { Skill.set(t, i + 1, in: &$0) } } }
                            .font(.subheadline.weight(.semibold)).padding(.horizontal, 14).frame(minHeight: 44).background(Ink.fill, in: .capsule).buttonStyle(RowButton())
                    }
                }
                .contextMenu {
                    if i != now || end { Button("Hier weitermachen", systemImage: "figure.gymnastics") { withAnimation(.snappy) { store.skill { Skill.set(t, i, in: &$0) } } } }
                }
            }
        }
    }

    private func note(_ s: SkillState, _ t: Track, _ i: Int, _ m: Move, _ past: Bool, _ on: Bool) -> String {
        let best = Skill.best(s, m.id).map { "Bestwert \($0)\(m.hold ? " s" : "")" }
        if past { return best ?? "Kannst du" }
        let by = "\(m.dose), bis \(Skill.due(s, t, i, goal: store.data.goalDay).dayMonth)"
        return on && (s.hits[t.rawValue] ?? 0) > 0 ? "Noch einmal so, dann geht es weiter" : by
    }
}

/// So geht die Übung
struct MoveView: View {
    var move: Move
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    FigureView(id: move.id, moving: true, cropped: true, stage: true).frame(height: 230).frame(maxWidth: .infinity).padding(.vertical, 12)
                    Text(move.name).font(.title.weight(.bold)).fixedSize(horizontal: false, vertical: true)
                    Text("\(move.sets) × \(move.goal) \(move.unit). Klappt das an zwei Tagen, kommt die nächste Stufe.").foregroundStyle(Ink.soft).padding(.top, 4).fixedSize(horizontal: false, vertical: true)
                    MoveHow(move: move).padding(.top, 20)
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 40)
            }
            .scrollIndicators(.hidden)
            .background(.black)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Fertig") { dismiss() } } }
            .toolbarBackground(.hidden, for: .navigationBar)
        }
    }
}

struct MoveHow: View {
    var move: Move

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(move.setup).fixedSize(horizontal: false, vertical: true)
            ForEach(Array(move.steps.enumerated()), id: \.offset) { i, t in
                HStack(alignment: .firstTextBaseline, spacing: 14) {
                    Text("\(i + 1)").font(.tall(24)).frame(width: 14, alignment: .leading)
                    Text(t).fixedSize(horizontal: false, vertical: true)
                }
            }
            VStack(alignment: .leading, spacing: 3) {
                Text("Häufiger Fehler").font(.subheadline.weight(.semibold))
                Text(move.mistake).foregroundStyle(Ink.soft).fixedSize(horizontal: false, vertical: true)
            }
            .padding(.top, 6)
        }
    }
}

/// Die geführte Einheit: Handgelenke, dann Satz für Satz. Beim Halten zählt eine Stimme mit, denn kopfüber siehst du nichts.
struct SkillRun: View {
    var today: Skill.Today
    /// Danach geht es direkt mit dem Training weiter
    var onward: (() -> Void)? = nil
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var phase

    private enum Mode: Equatable { case warm, ready, hold, pause, end }

    @State private var mode = Mode.warm
    @State private var at = 0
    @State private var sets: [String: [Int]] = [:]
    /// Zahl vom letzten Satz, die du noch ändern kannst
    @State private var value = 0
    @State private var clock = Countdown(60)
    /// Wann das Halten losging, nach dem Vorlauf
    @State private var from = Date()
    @State private var told = 0
    @State private var news: [Skill.News] = []
    @State private var how = false
    @State private var leave = false
    /// Das Training hat übernommen: Bildschirm und Stimme bleiben an
    @State private var handed = false
    private static let lead = 6.0

    private var move: Move { today.moves[at].move }
    private var made: [Int] { sets[move.id] ?? [] }
    /// Das war der letzte Satz von allem
    private var last: Bool { at == today.moves.count - 1 && made.count >= move.sets }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            top
            TimelineView(.periodic(from: .now, by: 0.1)) { t in
                VStack(alignment: .leading, spacing: 0) { page(max(t.date, Date())) }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                    .onChange(of: Int(t.date.timeIntervalSinceReferenceDate * 10)) { tick(Date()) }
            }
            buttons.padding(.bottom, 14)
        }
        .padding(.horizontal, 24)
        .background(.black)
        .onAppear {
            UIApplication.shared.isIdleTimerDisabled = true
            CoachService.shared.begin()
            demo()
            if mode == .warm { say("Handgelenke aufwärmen") }
        }
        .onDisappear { if !handed { UIApplication.shared.isIdleTimerDisabled = false; CoachService.shared.end() } }
        .onChange(of: phase) { _, p in if p == .background, mode == .hold { mode = .ready } }
        .sheet(isPresented: $how) { MoveView(move: move) }
        .confirmationDialog("Schon fertig?", isPresented: $leave, titleVisibility: .visible) {
            if !sets.isEmpty { Button(onward == nil ? "Speichern und beenden" : "Speichern, weiter zum Training") { finish() } }
            if onward != nil, sets.isEmpty { Button("Ohne Handstand zum Training") { close() } }
            Button("Es zwickt etwas") { hurt() }
            Button(sets.isEmpty ? "Beenden" : "Verwerfen", role: .destructive) { dismiss() }
            Button("Weiter üben", role: .cancel) {}
        }
        .sensoryFeedback(.success, trigger: made.count)
    }

    private func demo() {
        switch Demo.value("-open") {
        case "skill-run-set": mode = .ready
        case "skill-run-hold": mode = .hold; from = Date().addingTimeInterval(-17)
        case "skill-run-pause": sets[move.id] = [move.goal]; value = move.goal; clock = Countdown(60); mode = .pause
        case "skill-run-end": sets = Dictionary(uniqueKeysWithValues: today.moves.map { ($0.move.id, Array(repeating: $0.move.goal, count: $0.move.sets)) }); finish()
        default: break
        }
    }

    private func say(_ t: String) { if !Demo.isOn { CoachService.shared.tell(t) } }

    private var top: some View {
        HStack(spacing: 14) {
            if mode != .end { Button { leave = true } label: { GlassIcon(name: "xmark", size: 15) }.accessibilityLabel("Beenden") }
            HStack(spacing: 5) {
                ForEach(today.moves.indices, id: \.self) { i in
                    GeometryReader { g in
                        let m = today.moves[i].move, share = min(1, Double(sets[m.id]?.count ?? 0) / Double(m.sets))
                        Capsule().fill(Color.white.opacity(0.24))
                        Capsule().fill(.white).frame(width: g.size.width * share)
                    }
                    .frame(height: 4)
                }
            }
            .accessibilityHidden(true)
            CoachButton()
        }
        .frame(minHeight: 44)
        .buttonStyle(.plain)
        .padding(.top, 6)
    }

    @ViewBuilder private func page(_ now: Date) -> some View {
        switch mode {
        case .warm:
            head("Handgelenke", "Vierfüßler, Hände flach. Schieb die Schultern langsam über die Finger und zurück, danach mit den Fingern nach hinten.")
            figure("wrist")
            big("\(Int(clock.left(now).rounded(.up)))", "Sekunden")
        case .ready:
            head(move.name, "Satz \(made.count + 1) von \(move.sets)")
            Button { how = true } label: { figure(move.id) }.buttonStyle(RowButton()).accessibilityLabel("Anleitung")
            big("\(move.goal)", move.unit)
        case .hold:
            let t = now.timeIntervalSince(from)
            head(move.name, t < 0 ? "Geh in Position" : t < Double(move.goal) ? "Halten, Ziel \(move.goal) Sekunden" : "Ziel geschafft, komm sauber runter")
            figure(move.id)
            big(t < 0 ? "\(Int((-t).rounded(.up)))" : "\(Int(t))", t < 0 ? "Gleich geht es los" : "Sekunden", t >= Double(move.goal) ? Ink.gain : .white)
        case .pause:
            head(last ? "Letzter Satz geschafft" : "Pause", last ? "Stimmt die Zahl?" : made.count >= move.sets ? "Danach: \(today.moves[min(at + 1, today.moves.count - 1)].move.name)" : "Danach: Satz \(made.count + 1) von \(move.sets)")
            Spacer(minLength: 0)
            if !last { big("\(Int(clock.left(now).rounded(.up)))", "Sekunden Pause") }
            Spacer(minLength: 0)
            Text("Wie viel war es wirklich?").font(.subheadline).foregroundStyle(Ink.soft)
            Stepper_(text: "\(value)", label: move.unit, size: 64, minus: { change(-1) }, plus: { change(1) }).padding(.top, 6).padding(.bottom, 24)
        case .end:
            result
        }
    }

    private func head(_ title: String, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.title.weight(.bold)).fixedSize(horizontal: false, vertical: true)
            Text(text).foregroundStyle(Ink.soft).fixedSize(horizontal: false, vertical: true)
        }
        .padding(.top, 18)
    }

    private func figure(_ id: String) -> some View {
        FigureView(id: id, moving: true, cropped: true, stage: true).frame(maxWidth: .infinity, minHeight: 120, maxHeight: .infinity).padding(.vertical, 16)
    }

    private func big(_ n: String, _ label: String, _ color: Color = .white) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(n).font(.tall(104)).foregroundStyle(color).monospacedDigit()
            Text(label).foregroundStyle(Ink.soft)
        }
        .padding(.bottom, 14)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private var buttons: some View {
        switch mode {
        case .warm:
            Button("Weiter") { set() }.buttonStyle(SolidButton())
            if onward != nil { Button("Heute ohne Handstand") { close() }.font(.subheadline.weight(.semibold)).foregroundStyle(Ink.soft).frame(maxWidth: .infinity, minHeight: 48).buttonStyle(RowButton()) }
        case .ready:
            if move.hold { Button("Los, in \(Int(Self.lead)) Sekunden") { hold() }.buttonStyle(SolidButton()) } else { Button("Satz fertig") { add(move.goal) }.buttonStyle(SolidButton()) }
            Button("So geht’s") { how = true }.font(.subheadline.weight(.semibold)).foregroundStyle(Ink.soft).frame(maxWidth: .infinity, minHeight: 48).buttonStyle(RowButton())
        case .hold: Button("Stopp") { add(max(0, Int(Date().timeIntervalSince(from)))) }.buttonStyle(SolidButton())
        case .pause: Button(last ? "Abschließen" : "Weiter") { next() }.buttonStyle(SolidButton())
        case .end: Button(onward == nil ? "Fertig" : "Weiter zum Training") { close() }.buttonStyle(SolidButton())
        }
    }

    private var result: some View {
        VStack(alignment: .leading, spacing: 0) {
            Spacer(minLength: 0)
            Text("Geschafft").font(.largeTitle.weight(.bold))
            let n = Skill.streak(store.skill, on: store.trainDay)
            Text(n > 1 ? "\(n) Tage am Stück geübt" : "Tag eins. Morgen wieder.").foregroundStyle(Ink.soft).padding(.top, 4).padding(.bottom, 18)
            ForEach(Array(news.enumerated()), id: \.offset) { _, x in
                Hairline()
                let w = words(x)
                VStack(alignment: .leading, spacing: 2) {
                    Text(w.0).font(.body.weight(.semibold))
                    Text(w.1).font(.subheadline).foregroundStyle(w.2 ? Ink.gain : Ink.soft).fixedSize(horizontal: false, vertical: true)
                }
                .padding(.vertical, 14)
            }
            Hairline()
            Spacer(minLength: 0)
        }
    }

    private func words(_ n: Skill.News) -> (String, String, Bool) {
        switch n {
        case let .up(t, m): return (t.title, "Nächste Stufe: \(m.name)", true)
        case let .almost(t): return (t.title, "Ziel geschafft. Noch einmal so, dann kommt die nächste Stufe.", true)
        case let .goal(t): return (t.title, "Du bist ganz oben angekommen.", true)
        case let .keep(t): return (t.title, "Bleibt auf dieser Stufe. Das Üben zählt trotzdem.", false)
        }
    }

    // MARK: Ablauf

    private func tick(_ now: Date) {
        switch mode {
        case .warm: if clock.left(now) <= 0 { AudioServicesPlaySystemSound(1013); set() }
        case .pause: if !last, clock.left(now) <= 0 { AudioServicesPlaySystemSound(1013); next() }
        case .hold:
            let t = Int(now.timeIntervalSince(from).rounded(.down))
            guard t != told else { return }
            told = t
            if (-3)...(-1) ~= t { say("\(-t)") }
            else if t == 0 { AudioServicesPlaySystemSound(1013); say("Halten") }
            else if t == move.goal { AudioServicesPlaySystemSound(1013); say("Ziel geschafft") }
            else if t > 0, t % 10 == 0 { say("\(t)") }
        default: break
        }
    }

    private func set() {
        mode = .ready
        say(made.isEmpty ? move.name : "Satz \(made.count + 1)")
    }

    private func hold() {
        from = Date().addingTimeInterval(Self.lead)
        told = Int(-Self.lead)
        mode = .hold
    }

    private func add(_ n: Int) {
        value = n
        sets[move.id, default: []].append(n)
        clock = Countdown(Double(Skill.pause(move)))
        mode = .pause
    }

    private func change(_ by: Int) {
        value = min(600, max(0, value + by))
        guard let n = sets[move.id]?.count, n > 0 else { return }
        sets[move.id]?[n - 1] = value
    }

    private func next() {
        if last { finish(); return }
        if made.count >= move.sets { at += 1 }
        set()
    }

    private func finish() {
        // Ein Satz mit null war keiner
        let real = sets.mapValues { $0.filter { $0 > 0 } }
        store.skill { news = Skill.finish(real, on: store.trainDay, in: &$0) }
        guard !news.isEmpty else { close(); return }
        withAnimation(.snappy) { mode = .end }
        say("Geschafft")
    }

    private func close() {
        guard let onward else { dismiss(); return }
        handed = true
        onward()
    }

    private func hurt() {
        let real = sets.mapValues { $0.filter { $0 > 0 } }
        store.skill { s in
            _ = Skill.finish(real, on: store.trainDay, in: &s)
            Skill.hurt(on: store.today, in: &s)
        }
        dismiss()
    }
}
