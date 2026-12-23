import Charts
import SwiftUI

struct WorkoutStart: Identifiable {
    var focus: Focus
    var place: Place
    var id: String { focus.rawValue + place.rawValue }
}

struct TrainingView: View {
    @Environment(AppStore.self) private var store
    @State private var editing: DayPlan?
    @State private var detail: Exercise?
    @State private var running: WorkoutStart?
    @State private var extra = false
    @State private var dad = false

    private var plan: DayPlan { store.plan }
    private var focus: Focus? { plan.focus ?? (extra ? Planner.nextFocus(store.data, before: store.today + 1) : nil) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                ScreenTitle(text: "Training") {
                    Button { dad = true } label: {
                        Label("Papa-Tage", systemImage: "house.fill").font(.subheadline.weight(.semibold)).padding(.horizontal, 16).frame(minHeight: 44).background(Ink.fill, in: .capsule)
                    }
                    .buttonStyle(RowButton())
                }
                week.padding(.top, 12)
                if let f = focus { session(f).padding(.top, 24) } else { off.padding(.top, 34) }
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
        .sheet(item: $detail) { ExerciseView(exercise: $0) }
        .fullScreenCover(item: $running) { WorkoutView(focus: $0.focus, place: $0.place) }
        .onAppear {
            if Demo.value("-open") == "exercise" { detail = Library.get("bench") }
            if Demo.value("-open") == "day" { editing = plan }
            if let w = Demo.value("-open"), w.hasPrefix("workout") || w == "push-end" { running = WorkoutStart(focus: w == "push-end" ? .push : .pull, place: .home) }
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
                RoundedRectangle(cornerRadius: 14).fill(now ? Color.white : .clear)
                if d.done { Image(systemName: "checkmark").font(.system(size: 17, weight: .bold)).foregroundStyle(now ? .black : Ink.gain) }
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
        .accessibilityLabel("\(d.day.longName), \(d.focus?.title ?? d.kind.label)\(d.kind == .both ? ", auch Fußball" : "")\(d.place == .dad ? ", bei Papa" : "")\(d.done ? ", geschafft" : "")")
        .accessibilityHint("Tag ändern")
    }

    // MARK: Heute

    private func session(_ f: Focus) -> some View {
        let place = plan.place
        let list = Planner.exercises(store.data, f, place)
        return VStack(alignment: .leading, spacing: 0) {
            Text(f.title).font(.title2.weight(.semibold))
            HStack {
                Text(plan.done ? "Heute geschafft" : "\(list.count) Übungen, \(Planner.minutes(list, store.data)) Minuten").font(.subheadline).foregroundStyle(Ink.soft).lineLimit(1).minimumScaleFactor(0.85)
                Spacer(minLength: 12)
                if !plan.done {
                    Picker("Ort", selection: Binding(get: { place }, set: { p in store.update { $0.placeFor[$0.key(store.today)] = p } })) {
                        Text("Zuhause").tag(Place.home)
                        Text("Papa").tag(Place.dad)
                    }
                    .pickerStyle(.segmented)
                    .frame(width: 158)
                }
            }
            .padding(.top, 4)
            if plan.kind == .both, !plan.done {
                Text("Heute ist auch Fußball. Lass dazwischen am besten ein paar Stunden.").font(.subheadline).foregroundStyle(Ink.soft).fixedSize(horizontal: false, vertical: true).padding(.top, 10)
            }
            VStack(spacing: 0) {
                ForEach(list) { e in
                    Button { detail = e } label: { row(e) }.buttonStyle(RowButton())
                    if e != list.last { Hairline(inset: 76) }
                }
            }
            .padding(.top, 12)
            .animation(.snappy, value: place)
        }
    }

    private func row(_ e: Exercise) -> some View {
        let s = store.data.state(e.id)
        let under = e.kind == .weight ? Progression.loadText(e, s.load) : s.level > 0 ? e.levels[s.level] : e.note
        return HStack(spacing: 16) {
            FigureView(id: e.id, weight: 4, cropped: true).frame(width: 60, height: 56)
            VStack(alignment: .leading, spacing: 1) {
                Text(e.name).font(.body.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.8)
                if !under.isEmpty { Text(under).font(.subheadline).foregroundStyle(Ink.soft).lineLimit(1).minimumScaleFactor(0.8) }
            }
            Spacer(minLength: 8)
            Text(e.kind == .hold ? "\(e.sets) × \(s.target) s" : "\(e.sets) × \(s.target)").font(.tall(29))
        }
        .frame(minHeight: 76)
        .accessibilityElement(children: .combine)
        .accessibilityHint("Zeigt, wie die Übung geht")
    }

    private var off: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(plan.kind == .football ? "Heute ist Fußball" : "Heute ist Pause").font(.title2.weight(.semibold))
            Text(plan.kind == .football
                 ? "Das deckt deine Beine ab. Morgen geht es mit \(Planner.nextFocus(store.data, before: store.today + 1).title) weiter, wenn Training dran ist."
                 : "Muskeln wachsen in der Pause, nicht beim Training. Iss genug Eiweiß und schlaf lang.")
                .foregroundStyle(Ink.soft).fixedSize(horizontal: false, vertical: true)
            Button("Trotzdem trainieren") { withAnimation { extra = true } }.buttonStyle(SolidButton(quiet: true)).padding(.top, 16)
        }
    }

    @ViewBuilder private var start: some View {
        if let f = focus, !plan.done {
            let draft = store.data.draft.flatMap { $0.day == store.today ? $0 : nil }
            Button(draft == nil ? "Training starten" : "Training fortsetzen") {
                running = WorkoutStart(focus: draft?.focus ?? f, place: draft?.place ?? plan.place)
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
                Picker("Was steht an?", selection: Binding(get: { store.data.week[day.weekday] }, set: { v in store.update { $0.week[day.weekday] = v } })) {
                    ForEach(DayKind.allCases, id: \.self) { Text($0.label).tag($0) }
                }
            }
            part("Wo bist du?", "Gilt nur für den \(day.dayMonth).") {
                Picker("Wo bist du?", selection: Binding(get: { store.data.place(on: day) }, set: { v in if v != store.data.place(on: day) { store.toggleDad(day) } })) {
                    Text("Zuhause").tag(Place.home)
                    Text("Bei Papa").tag(Place.dad)
                }
            }
            Spacer(minLength: 0)
            Button("Fertig") { dismiss() }.buttonStyle(SolidButton()).padding(.bottom, 12)
        }
        .padding(.horizontal, 24)
    }

    private func part(_ title: String, _ note: String, @ViewBuilder _ picker: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(.body.weight(.semibold))
            picker().pickerStyle(.segmented)
            Text(note).font(.footnote).foregroundStyle(Ink.soft)
        }
    }
}

/// So geht die Übung, dein Stand und dein Verlauf
struct ExerciseView: View {
    var exercise: Exercise
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    private var e: Exercise { exercise }

    var body: some View {
        let s = store.data.state(e.id)
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    FigureView(id: e.id, moving: true, cropped: true).frame(height: 230).frame(maxWidth: .infinity).padding(.vertical, 12)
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
                                 minus: { change(e.kind == .hold ? -Int(e.step) : -1, 0) }, plus: { change(e.kind == .hold ? Int(e.step) : 1, 0) })
                        Spacer()
                        if e.kind == .weight {
                            Stepper_(text: Num.de(s.load), label: "kg \(e.note)", size: 64, minus: { change(0, -e.step) }, plus: { change(0, e.step) })
                        }
                    }
                    .padding(.top, 20)
                    if e.kind == .weight, e.note == "pro Seite", let p = Progression.plates(s.load), !p.isEmpty {
                        Text("Scheiben pro Seite: \(p.map { Num.de($0) }.joined(separator: " + "))").font(.subheadline).foregroundStyle(Ink.soft).padding(.top, 12)
                    }
                    chart.padding(.top, 28)
                    swap.padding(.top, 24)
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

    private func note(_ title: String, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title).font(.subheadline.weight(.semibold))
            Text(text).foregroundStyle(Ink.soft).fixedSize(horizontal: false, vertical: true)
        }
    }

    private func change(_ reps: Int, _ load: Double) {
        store.update { d in
            var s = d.state(e.id)
            s.target = max(1, s.target + reps)
            if e.kind == .weight { s.load = max(e.step, s.load + load) }
            d.states[e.id] = s
        }
    }

    @ViewBuilder private var chart: some View {
        let p = Strength.series(store.data, e.id)
        if p.count >= 3, let a = p.first?.value, a > 0, let c = Strength.change(store.data, e.id) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .firstTextBaseline) {
                    Text("Kraft seit dem Start").font(.body.weight(.semibold))
                    Spacer()
                    Text(Num.change(c)).font(.tall(30)).foregroundStyle(c > 0 ? Ink.gain : .white)
                }
                Chart(p, id: \.day) { q in
                    LineMark(x: .value("Tag", q.day.date), y: .value("Kraft", (q.value / a - 1) * 100))
                        .foregroundStyle(.white).lineStyle(StrokeStyle(lineWidth: 2.2, lineCap: .round, lineJoin: .round))
                }
                .chartYAxis { AxisMarks(position: .leading, values: .automatic(desiredCount: 3)) { v in
                    AxisGridLine().foregroundStyle(Ink.line)
                    AxisValueLabel { if let d = v.as(Double.self) { Text(Num.change(d)) } }
                } }
                .chartXAxis { AxisMarks(values: .automatic(desiredCount: 3)) { v in
                    AxisValueLabel { if let d = v.as(Date.self) { Text(Day(d).short) } }
                } }
                .frame(height: 140)
            }
        }
    }

    @ViewBuilder private var swap: some View {
        let slot = store.data.swaps.first { $0.value == e.id }?.key ?? e.id
        let choices = ([slot] + Library.get(slot).swaps).filter { $0 != e.id }
        if !choices.isEmpty {
            Menu {
                ForEach(choices, id: \.self) { id in
                    Button(Library.get(id).name) {
                        store.update { d in if id == slot { d.swaps[slot] = nil } else { d.swaps[slot] = id } }
                        dismiss()
                    }
                }
            } label: {
                Text("Gegen eine andere Übung tauschen").font(.body.weight(.semibold)).frame(maxWidth: .infinity, minHeight: 54).background(Ink.fill, in: .capsule)
            }
            .buttonStyle(RowButton())
        }
    }
}
