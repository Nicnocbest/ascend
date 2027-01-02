import SwiftUI

struct WorkoutStart: Identifiable {
    var focus: Focus
    var place: Place
    /// Kommt zuerst, solange Arme und Schultern frisch sind. nil: schon geübt, Pause oder mitten im Training
    var skill: Skill.Today? = nil
    var id: String { focus.rawValue + place.rawValue }
}

/// Ein Training am Stück: erst Handstand, dann die Übungen
private struct FullWorkout: View {
    var start: WorkoutStart
    @State private var stood = false

    var body: some View {
        if let t = start.skill, !stood {
            SkillRun(today: t, onward: { withAnimation(.easeInOut(duration: 0.35)) { stood = true } }).transition(.opacity)
        } else {
            WorkoutView(focus: start.focus, place: start.place).transition(.opacity)
        }
    }
}

struct TrainingView: View {
    @Environment(AppStore.self) private var store
    @State private var editing: DayPlan?
    @State private var detail: Exercise?
    @State private var move: Move?
    @State private var plates = false
    @State private var running: WorkoutStart?
    /// An diesem freien Tag willst du trotzdem trainieren. Am nächsten gilt wieder der Plan.
    @State private var extra: Day?
    @State private var dad = false
    @State private var path = false
    @State private var form = false

    private var plan: DayPlan { store.plan }
    /// Angefangen und noch nicht gespeichert
    private var draft: Draft? { store.data.draft.flatMap { $0.runs(on: store.today) ? $0 : nil } }
    private var focus: Focus? { plan.focus ?? draft?.focus ?? (extra == store.today ? Planner.nextFocus(store.data, before: store.today + 1) : nil) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                ScreenTitle(text: "Training") {
                    Button { dad = true } label: { GlassLabel(text: "Papa-Tage", icon: "house.fill") }.buttonStyle(.plain)
                }
                week.padding(.top, 14)
                block.padding(.top, 18)
                if let f = focus { session(f).padding(.top, 26) } else { off.padding(.top, 30) }
                SkillCard().padding(.top, 34)
                HistoryRow().padding(.top, 26)
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 28)
        }
        .scrollIndicators(.hidden)
        .modifier(DemoScroll())
        .modifier(TopEdge())
        .background(.black)
        .safeAreaInset(edge: .bottom) { start }
        .sheet(item: $editing) { DaySheet(plan: $0).presentationDetents([.medium]) }
        .sheet(isPresented: $dad) { DadSheet().presentationDetents([.medium]) }
        .sheet(isPresented: $path) { PathSheet() }
        .sheet(isPresented: $form) { FormSheet().presentationDetents([.fraction(0.8), .large]) }
        .sheet(isPresented: $plates) { DadPlates() }
        .sheet(item: $move) { MoveView(move: $0) }
        .sheet(item: $detail) { ExerciseView(exercise: $0, focus: focus ?? .push, place: plan.place) }
        .fullScreenCover(item: $running) { FullWorkout(start: $0).background(.black) }
        .onAppear {
            if Demo.value("-open") == "exercise" { detail = Library.get(Demo.value("-pick") ?? "bench") }
            if Demo.value("-open") == "full", let f = focus { running = WorkoutStart(focus: f, place: plan.place, skill: skill(f)) }
            if Demo.value("-open") == "day" { editing = plan }
            if Demo.value("-open") == "dadplates" { plates = true }
            if Demo.value("-open") == "path" { path = true }
            if let w = Demo.value("-open"), w.hasPrefix("workout") || w == "push-end" { running = WorkoutStart(focus: w == "push-end" || Demo.value("-focus") == "push" ? .push : .pull, place: Demo.value("-place").flatMap(Place.init) ?? .home) }
        }
    }

    // MARK: Woche

    private var week: some View {
        HStack(spacing: 0) {
            ForEach(Planner.week(store.data, containing: store.today)) { d in
                Button { editing = d } label: { cell(d) }.buttonStyle(RowButton())
            }
        }
        .padding(.horizontal, -6)
    }

    private func cell(_ d: DayPlan) -> some View {
        let now = d.day == store.today, past = d.day < store.today
        let ink: Color = now ? .black : past && !d.done ? Ink.faint : .white
        return VStack(spacing: 6) {
            Text(d.day.shortName).font(.footnote.weight(.semibold)).foregroundStyle(now ? .white : Ink.soft)
            ZStack {
                RoundedRectangle(cornerRadius: 15).fill(now ? Color.white : .clear)
                if d.done { Image(systemName: "checkmark").font(.system(size: 17, weight: .bold)).foregroundStyle(now ? .black : Ink.gain) }
                else if d.ill { Image(systemName: "bed.double").font(.system(size: 15)).foregroundStyle(now ? .black : Ink.soft) }
                else {
                    switch d.kind {
                    case .training, .both: Image(systemName: "dumbbell").font(.system(size: 17)).foregroundStyle(ink)
                    case .football: Image(systemName: "soccerball").font(.system(size: 18)).foregroundStyle(ink)
                    case .rest: Capsule().fill(now ? .black : Ink.faint).frame(width: 12, height: 2)
                    }
                }
            }
            .frame(height: 46)
            DayMarks(plan: d)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(d.day.longName), \(d.focus?.title ?? (d.ill ? "ausruhen" : d.kind.label))\(d.kind == .both ? ", auch Fußball" : "")\(d.place == .dad ? ", bei Papa" : "")\(d.done ? ", geschafft" : "")")
        .accessibilityHint("Tag ändern")
    }

    // MARK: Wo du im Block stehst

    private var block: some View {
        let p = store.phase
        return Button { path = true } label: {
            HStack(spacing: 16) {
                PhaseSteps(index: p.index).frame(width: 58, height: 40)
                VStack(alignment: .leading, spacing: 2) {
                    Text(p.title).font(.body.weight(.semibold))
                    Text(p.text).font(.subheadline).foregroundStyle(Ink.soft).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.system(size: 14, weight: .semibold)).foregroundStyle(Ink.faint)
            }
            .padding(.vertical, 14)
            .overlay(alignment: .top) { Hairline() }
            .overlay(alignment: .bottom) { Hairline() }
        }
        .buttonStyle(RowButton())
        .accessibilityElement(children: .combine)
        .accessibilityHint("Zeigt den Weg bis zum Zieltag")
    }

    // MARK: Heute

    /// Der Handstand vor dem Training. An einem spontanen Brusttag bleibt das Drücken weg, deshalb zählt der Tag, der wirklich läuft.
    private func skill(_ f: Focus) -> Skill.Today? {
        guard !store.form.sick, !Skill.resting(store.skill, store.today), !Skill.done(store.skill, on: store.today) else { return nil }
        return Skill.today(store.skill, on: store.today, focus: f, light: store.phase.light || store.form.form == .easy)
    }

    private func session(_ f: Focus) -> some View {
        let place = plan.place, stand = plan.done || draft != nil ? nil : skill(f)
        // Danach steht hier, was du wirklich gemacht hast
        let made = store.data.session(on: store.today)
        let list = made.map { s in s.logs.map { Library.get($0.id) } } ?? Planner.exercises(store.data, f, place)
        let doses = store.doses(list)
        return VStack(alignment: .leading, spacing: 0) {
            Text(f.title).font(.title2.weight(.semibold))
            HStack {
                Text(plan.done ? "Heute geschafft" : "\(list.count + (stand?.moves.count ?? 0)) Übungen, \(Planner.minutes(list, store.data, doses) + (stand.map(Skill.minutes) ?? 0)) Minuten").font(.subheadline).foregroundStyle(Ink.soft).lineLimit(1).minimumScaleFactor(0.85)
                Spacer(minLength: 12)
                if !plan.done {
                    Segments(options: [Place.home, .dad], selected: place, name: { $0 == .home ? "Zuhause" : "Papa" }) { p in store.update { $0.placeFor[$0.key(store.today)] = p } }
                        .frame(width: 172)
                }
            }
            .padding(.top, 4)
            // In der leichten Woche bestimmt die Woche, das steht schon darüber
            if !plan.done, !store.phase.light || store.form.sick { today(doses, list).padding(.top, 14) }
            if !plan.done, store.rowed(list) > 0 { PostureHint(sets: store.rowed(list)).padding(.top, 14) }
            if plan.kind == .both, !plan.done {
                Text("Heute ist auch Fußball. Lass dazwischen am besten ein paar Stunden.").font(.subheadline).foregroundStyle(Ink.soft).fixedSize(horizontal: false, vertical: true).padding(.top, 10)
            }
            if place == .dad, !plan.done, Rack.dad.isEmpty { bar.padding(.top, 14) }
            VStack(spacing: 0) {
                ForEach(stand?.moves.map(\.move) ?? []) { m in
                    Button { move = m } label: { row(m) }.buttonStyle(RowButton())
                    Hairline(inset: 76)
                }
                ForEach(Array(zip(list, doses)), id: \.0.id) { e, d in
                    Button { detail = e } label: { row(e, d, made?.logs.first { $0.id == e.id }) }.buttonStyle(RowButton())
                    if e != list.last { Hairline(inset: 76) }
                }
            }
            .padding(.top, 10)
            .animation(.snappy, value: place)
            .animation(.snappy, value: doses)
        }
    }

    /// Die Langhantel bei Papa kommt erst in den Plan, wenn klar ist, was drauf passt
    private var bar: some View {
        Button { plates = true } label: {
            HStack(spacing: 14) {
                Image(systemName: "dumbbell.fill").font(.system(size: 15, weight: .bold)).frame(width: 38, height: 38).background(Ink.fill, in: .circle)
                VStack(alignment: .leading, spacing: 1) {
                    Text("Langhantel bei Papa").font(.subheadline.weight(.semibold))
                    Text("Trag ein, welche Scheiben dort liegen. Dann ist sie im Plan.").font(.subheadline).foregroundStyle(Ink.soft).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.system(size: 14, weight: .semibold)).foregroundStyle(Ink.faint)
            }
            .contentShape(.rect)
        }
        .buttonStyle(RowButton())
        .accessibilityElement(children: .combine)
    }

    /// Nur das, was die Tagesform selbst ändert. Was die Woche bringt, steht darüber.
    private func today(_ doses: [Dose], _ list: [Exercise]) -> some View {
        let f = store.form, up = f.form == .strong && !f.sick
        let icon = f.sick ? "bed.double.fill" : up ? "arrow.up.right" : f.form == .easy ? "arrow.down.right" : "equal"
        return Button { form = true } label: {
            HStack(spacing: 14) {
                Image(systemName: icon)
                    .font(.system(size: 15, weight: .bold)).foregroundStyle(up ? Color.black : .white)
                    .frame(width: 38, height: 38).background(up ? Ink.gain : Ink.fill, in: .circle)
                VStack(alignment: .leading, spacing: 1) {
                    Text(f.sick ? f.title : "Tagesform: \(f.form.label)").font(.subheadline.weight(.semibold))
                    Text(effect(doses, list)).font(.subheadline).foregroundStyle(Ink.soft).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
            .contentShape(.rect)
        }
        .buttonStyle(RowButton())
        .accessibilityElement(children: .combine)
        .accessibilityHint("Tagesform ändern")
    }

    private func effect(_ doses: [Dose], _ list: [Exercise]) -> String {
        let f = store.form
        if f.sick { return "Ruh dich aus. Wenn du trotzdem trainierst, wird es überall ein Satz weniger." }
        switch f.form {
        case .easy: return "Überall ein Satz weniger und etwas leichter."
        case .normal: return "Genau nach Plan."
        case .strong:
            let plain = Dosing.doses(store.data, list, form: .normal, phase: store.phase, rows: store.rows)
            let extra = zip(doses, plain).contains { $0.sets > $1.sets }, open = doses.contains(where: \.open)
            let plus = "Bei + im letzten Satz so viele, wie sauber gehen."
            if extra { return open ? "Ein Satz extra bei der ersten Übung. " + plus : "Ein Satz extra bei der ersten Übung." }
            return open ? plus : "Du bist fit, aber die Schulter braucht noch Ruhe. Deshalb nach Plan."
        }
    }

    private func row(_ m: Move) -> some View {
        HStack(spacing: 16) {
            FigureView(id: m.id, weight: 4, cropped: true).frame(width: 60, height: 56)
            Text(m.name).font(.body.weight(.semibold)).lineLimit(2).minimumScaleFactor(0.8).multilineTextAlignment(.leading)
            Spacer(minLength: 8)
            Text(m.dose).font(.tall(29)).lineLimit(1)
        }
        .frame(minHeight: 76)
        .accessibilityElement(children: .combine)
        .accessibilityHint("Zeigt, wie die Übung geht")
    }

    private func row(_ e: Exercise, _ d: Dose, _ done: ExerciseLog?) -> some View {
        let s = store.data.state(e.id)
        let load = done?.sets.last?.load ?? d.load
        let level = done?.sets.last?.level ?? s.level
        let step = level > 0 && e.levels.indices.contains(level) ? e.levels[level] : e.note
        let under = e.kind == .weight ? Progression.loadText(e, load) : step
        return HStack(spacing: 16) {
            FigureView(id: e.id, weight: 4, cropped: true).frame(width: 60, height: 56)
            VStack(alignment: .leading, spacing: 1) {
                Text(e.name).font(.body.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.8)
                if !under.isEmpty { Text(under).font(.subheadline).foregroundStyle(Ink.soft).lineLimit(1).minimumScaleFactor(0.8) }
            }
            Spacer(minLength: 8)
            if let done {
                Text(reps(done, e)).font(.tall(27)).lineLimit(1).minimumScaleFactor(0.6)
            } else {
                HStack(spacing: 0) {
                    Text("\(d.sets)").foregroundStyle(d.sets > e.sets ? Ink.gain : .white).contentTransition(.numericText())
                    Text(" × \(s.target)\(d.open ? "+" : "")\(e.kind == .hold ? " s" : "")")
                }
                .font(.tall(29))
            }
        }
        .frame(minHeight: 76)
        .accessibilityElement(children: .combine)
        .accessibilityHint("Zeigt, wie die Übung geht")
    }

    /// "4 × 8", oder jeder Satz einzeln, wenn sie verschieden waren
    private func reps(_ l: ExerciseLog, _ e: Exercise) -> String {
        let r = l.sets.map(\.reps), unit = e.kind == .hold ? " s" : ""
        if let a = r.first, r.allSatisfy({ $0 == a }) { return "\(r.count) × \(a)\(unit)" }
        return r.map { "\($0)" }.joined(separator: " ") + unit
    }

    private var off: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(plan.ill ? "Ruh dich aus" : plan.kind == .football ? "Heute ist Fußball" : "Heute ist Pause").font(.title2.weight(.semibold))
            Text(plan.ill ? "Verpasst hast du nichts. Danach geht es mit \(Planner.nextFocus(store.data, before: store.today + 1).title) weiter, die ersten Tage locker."
                 : plan.kind == .football
                 ? "Das deckt deine Beine ab. Morgen geht es mit \(Planner.nextFocus(store.data, before: store.today + 1).title) weiter, wenn Training dran ist."
                 : "Muskeln wachsen in der Pause, nicht beim Training. Iss genug Eiweiß und schlaf lang.")
                .foregroundStyle(Ink.soft).fixedSize(horizontal: false, vertical: true)
            Button(plan.ill ? "Ich bin wieder fit" : "Trotzdem trainieren") { withAnimation { if plan.ill { store.fit() } else { extra = store.today } } }
                .buttonStyle(SolidButton(quiet: true)).padding(.top, 16)
        }
    }

    @ViewBuilder private var start: some View {
        if let f = focus, !plan.done {
            Button(draft == nil ? "Training starten" : "Training fortsetzen") {
                running = WorkoutStart(focus: draft?.focus ?? f, place: draft?.place ?? plan.place, skill: draft == nil ? skill(f) : nil)
            }
            .buttonStyle(SolidButton())
            .padding(.horizontal, 24)
            .padding(.bottom, 10)
            .padding(.top, 24)
            .background(LinearGradient(colors: [.black.opacity(0), .black], startPoint: .top, endPoint: .init(x: 0.5, y: 0.45)))
        }
    }
}

/// Was an diesem Tag ansteht
struct DaySheet: View {
    var plan: DayPlan
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let day = plan.day
        VStack(alignment: .leading, spacing: 24) {
            Text("\(day.longName), \(day.dayMonth)").font(.title2.weight(.semibold)).padding(.top, 30)
            part("Was steht an?", "Gilt jeden \(day.longName).") {
                Segments(options: DayKind.allCases, selected: store.data.week[day.weekday], name: { $0.label }) { v in store.update { $0.week[day.weekday] = v } }
            }
            part("Wo bist du?", "Gilt nur für den \(day.dayMonth).") {
                Segments(options: [Place.home, .dad], selected: store.data.place(on: day), name: { $0.label }) { v in if v != store.data.place(on: day) { store.toggleDad(day) } }
            }
            Spacer(minLength: 0)
            Button("Fertig") { dismiss() }.buttonStyle(SolidButton()).padding(.bottom, 12)
        }
        .padding(.horizontal, 24)
    }

    private func part(_ title: String, _ note: String, @ViewBuilder _ picker: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(.body.weight(.semibold))
            picker()
            Text(note).font(.footnote).foregroundStyle(Ink.soft)
        }
    }
}

/// So geht die Übung, dein Stand und dein Verlauf
struct ExerciseView: View {
    var exercise: Exercise
    /// Aus welchem Training du kommst. Davon hängt ab, wogegen du tauschen kannst.
    var focus: Focus
    var place: Place
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    private var e: Exercise { exercise }

    var body: some View {
        let s = store.data.state(e.id)
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    FigureView(id: e.id, moving: true, cropped: true, stage: true).frame(height: 230).frame(maxWidth: .infinity).padding(.vertical, 12)
                    Text(e.name).font(.title.weight(.bold))
                    HStack(spacing: 8) {
                        Circle().fill(Ink.gain).frame(width: 8, height: 8)
                        Text(e.muscles).foregroundStyle(Ink.soft)
                    }
                    .padding(.top, 4)

                    Text(e.setup).padding(.top, 20)
                    VStack(alignment: .leading, spacing: 14) {
                        ForEach(Array(e.steps.enumerated()), id: \.offset) { i, t in
                            HStack(alignment: .firstTextBaseline, spacing: 14) {
                                Text("\(i + 1)").font(.tall(24)).frame(width: 14, alignment: .leading)
                                Text(t).fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                    .padding(.top, 16)
                    note("Häufiger Fehler", e.mistake).padding(.top, 22)
                    if let t = e.tip { note("Tipp", t).padding(.top, 14) }

                    Hairline().padding(.top, 26)
                    HStack(alignment: .top) {
                        Stepper_(text: "\(s.target)", label: e.kind == .hold ? "Sekunden" : "Wiederholungen", size: 64,
                                 minus: { change(e.kind == .hold ? -Int(e.step) : -1) }, plus: { change(e.kind == .hold ? Int(e.step) : 1) })
                        Spacer()
                        if e.kind == .weight {
                            Stepper_(text: Num.de(s.load), label: "kg \(e.note)", size: 64, minus: { lift(up: false) }, plus: { lift(up: true) })
                        }
                    }
                    .padding(.top, 20)
                    if e.kind == .weight { Plates(exercise: e, load: s.load).frame(maxWidth: .infinity, alignment: .trailing).padding(.top, 18) }
                    WayView(exercise: e).padding(.top, 34)
                    swap.padding(.top, 24)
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
    }

    private func note(_ title: String, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title).font(.subheadline.weight(.semibold))
            Text(text).foregroundStyle(Ink.soft).fixedSize(horizontal: false, vertical: true)
        }
    }

    private func lift(up: Bool) {
        store.update { d in
            var s = d.state(e.id)
            s.load = Progression.nudge(e, s.load, up: up)
            d.states[e.id] = s
        }
    }

    private func change(_ reps: Int) {
        store.update { d in
            var s = d.state(e.id)
            s.target = max(1, s.target + reps)
            d.states[e.id] = s
        }
    }

    @ViewBuilder private var swap: some View {
        let s = Planner.swaps(store.data, e.id, focus, place)
        if !s.choices.isEmpty {
            Menu {
                ForEach(s.choices, id: \.self) { id in
                    Button(Library.get(id).name) {
                        store.update { $0.swaps[s.slot] = id == s.slot ? nil : id }
                        dismiss()
                    }
                }
            } label: {
                Text("Gegen eine andere Übung tauschen").font(.body.weight(.semibold)).foregroundStyle(.white).frame(maxWidth: .infinity, minHeight: 56).glassEffect(.regular.interactive(), in: .capsule)
            }
            .buttonStyle(RowButton())
        }
    }
}
