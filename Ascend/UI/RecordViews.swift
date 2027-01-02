import SwiftUI

// MARK: Scheiben

/// Das Ende der Stange mit den Scheiben, die größte innen am Bund
struct PlateBar: View {
    /// kg auf dieser Seite
    var side: Double
    /// Was vorher drauf lag. Dann rutscht gleich um, was sich ändert.
    var from: Double? = nil
    var tall: CGFloat = 84
    /// Woraus es zusammengesteckt ist. nil heißt: aus deinen Scheiben zuhause
    var stock: [Double]? = nil
    @Environment(\.accessibilityReduceMotion) private var still
    @State private var arrived = false

    private var shown: Double { arrived || still ? side : from ?? side }
    private var scale: CGFloat { tall / Rack.height }

    var body: some View {
        let plates = Rack.layout(Progression.plates(shown, stock) ?? [])
        let end = plates.last.map { $0.x + $0.width + Rack.gap } ?? Rack.collar.x + Rack.collar.width + Rack.gap
        ZStack(alignment: .topLeading) {
            // Griff, Aufnahme, Bund
            piece(0, Rack.collar.x + 1, 8, 0.32)
            piece(Rack.collar.x + Rack.collar.width - 1, Rack.width - Rack.collar.x - Rack.collar.width + 1, 12, 0.43)
            piece(Rack.collar.x, Rack.collar.width, Rack.collar.height, 0.59)
            ForEach(plates) { plate($0).transition(.offset(x: 36).combined(with: .opacity)) }
            // Verschluss
            piece(end, 7, 20, 0.59)
        }
        .frame(width: Rack.width, height: tall + 18, alignment: .topLeading)
        .animation(still ? nil : .snappy(duration: 0.4), value: shown)
        .task {
            if from != nil, !arrived { try? await Task.sleep(for: .milliseconds(600)) }
            arrived = true
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
    }

    private var label: String {
        let p = Progression.plates(side, stock) ?? []
        return p.isEmpty ? "Keine Scheiben" : "Scheiben je Seite, von innen: " + p.map { Num.with($0, "kg") }.joined(separator: ", ")
    }

    private func piece(_ x: Double, _ width: Double, _ height: Double, _ shade: Double) -> some View {
        RoundedRectangle(cornerRadius: 3).fill(Color(white: shade))
            .frame(width: width, height: height * scale)
            .offset(x: x, y: (tall - height * scale) / 2)
    }

    private func plate(_ p: Rack.Plate) -> some View {
        VStack(spacing: 0) {
            RoundedRectangle(cornerRadius: 6).fill(Color(white: p.shade))
                .frame(width: p.width, height: p.height * scale)
                .frame(height: tall)
            Text(Num.de(p.kg)).font(.system(size: 12, weight: .semibold).width(.compressed)).foregroundStyle(Ink.soft)
                .fixedSize().frame(width: p.width, height: 18, alignment: .bottom)
        }
        .offset(x: p.x)
    }
}

/// Bild der Scheiben, oder ehrlich, dass das Gewicht nicht aufgeht
struct Plates: View {
    var exercise: Exercise
    var load: Double
    var from: Double? = nil
    var tall: CGFloat = 84

    var body: some View {
        if let problem = Rack.problem(exercise, load) {
            Text(problem).font(.subheadline).foregroundStyle(Ink.soft).lineLimit(4).fixedSize(horizontal: false, vertical: true)
        } else if let side = Rack.side(exercise, load) {
            HStack(alignment: .top, spacing: 10) {
                PlateBar(side: side, from: from, tall: tall, stock: Rack.stock(exercise))
                Text("je Seite").font(.footnote).foregroundStyle(Ink.soft).frame(height: tall)
            }
        }
    }
}

/// Welche Scheiben es zuhause oder bei Papa gibt. Danach richtet sich, wie schwer der Plan werden kann und was auf die Stange kommt.
struct PlatesPage: View {
    var place = Place.home
    @Environment(AppStore.self) private var store

    var body: some View {
        let have = place == .dad ? store.data.settings.dadPlates ?? [:] : store.data.settings.plates ?? Rack.home
        let half = Rack.half(have), full = half.reduce(0, +)
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text(place == .dad ? "Alles, was dort auf die Langhantel passt. Beide Seiten müssen gleich schwer sein, deshalb zählen nur Paare." : "Beide Seiten müssen gleich schwer sein, deshalb zählen nur Paare.").foregroundStyle(Ink.soft).fixedSize(horizontal: false, vertical: true)
                PlateBar(side: full, tall: 112, stock: half).frame(maxWidth: .infinity).padding(.top, 30)
                Figures(value: Num.with(full, "kg"), label: "passen auf jede Seite").padding(.top, 22).padding(.bottom, 20)
                ForEach(Rack.sizes, id: \.self) { kg in
                    Hairline()
                    row(kg, have[Rack.key(kg)] ?? 0)
                }
                Hairline()
            }
            .padding(.horizontal, 24)
            .padding(.top, 12)
            .padding(.bottom, 32)
        }
        .scrollIndicators(.hidden)
        .background(.black)
        .navigationTitle(place == .dad ? "Scheiben bei Papa" : "Deine Scheiben")
        .navigationBarTitleDisplayMode(.inline)
        .sensoryFeedback(.selection, trigger: have)
    }

    private func row(_ kg: Double, _ count: Int) -> some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 2) {
                Text(Num.with(kg, "kg")).font(.body.weight(.semibold))
                Text(note(count)).font(.subheadline).foregroundStyle(Ink.soft)
            }
            .accessibilityElement(children: .combine)
            Spacer(minLength: 8)
            key("minus", "Weniger Scheiben mit \(Num.with(kg, "kg"))") { store.setPlates(kg, count - 1, at: place) }.disabled(count == 0).opacity(count == 0 ? 0.4 : 1)
            Text("\(count)").font(.tall(32)).frame(width: 52).contentTransition(.numericText()).animation(.snappy, value: count)
                .accessibilityLabel(count == 1 ? "Eine Scheibe" : "\(count) Scheiben")
            key("plus", "Mehr Scheiben mit \(Num.with(kg, "kg"))") { store.setPlates(kg, count + 1, at: place) }
        }
        .frame(minHeight: 72)
    }

    private func note(_ n: Int) -> String {
        switch n {
        case 0: return "keine"
        case 1: return "nur eine, bleibt liegen"
        default: return "\(n / 2) pro Seite" + (n % 2 == 1 ? ", eine bleibt liegen" : "")
        }
    }

    private func key(_ icon: String, _ name: String, _ run: @escaping () -> Void) -> some View {
        Button(action: run) { Image(systemName: icon).font(.system(size: 15, weight: .semibold)).frame(width: 44, height: 44).background(Ink.fill, in: .circle) }
            .buttonStyle(RowButton()).accessibilityLabel(name)
    }
}

/// Dieselbe Seite zum Aufgehen aus dem Training
struct DadPlates: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            PlatesPage(place: .dad).toolbar { ToolbarItem(placement: .confirmationAction) { Button("Fertig") { dismiss() } } }
        }
    }
}

// MARK: Dein Weg

/// Wie weit du bei einer Übung gekommen bist
struct WayView: View {
    var exercise: Exercise
    @Environment(AppStore.self) private var store

    private var e: Exercise { exercise }

    var body: some View {
        let sessions = store.data.sessions
        let book = RecordBook(sessions), recent = RecordBook.recent(sessions, e.id), line = RecordBook.line(sessions, e.id)
        VStack(alignment: .leading, spacing: 0) {
            header(line)
            if recent.isEmpty {
                hint("Nach dem ersten Training mit dieser Übung steht hier, was du geschafft hast.").padding(.top, 8)
            } else {
                if let best = book.best[e.id] { record(best, beaten: book.all.contains { $0.exercise == e.id }).padding(.top, 10) }
                if line.count >= 2 {
                    Curve(points: line, mark: book.best[e.id]?.day).padding(.top, 18)
                } else {
                    hint("Ab dem zweiten Training siehst du hier eine Linie.").padding(.top, 14)
                }
                VStack(spacing: 0) {
                    ForEach(recent, id: \.session) { r in
                        Hairline()
                        row(r.day, r.log, record: book.bySession[r.session]?.contains { $0.exercise == e.id } == true)
                    }
                }
                .padding(.top, 18)
            }
        }
    }

    private func header(_ line: [Strength.Point]) -> some View {
        let change = line.count >= 2 ? (line[line.count - 1].value / line[0].value - 1) * 100 : 0
        return HStack(alignment: .firstTextBaseline) {
            Section_(title: "Dein Weg")
            if change >= 0.5 {
                Text(Num.change(change)).font(.tall(30)).foregroundStyle(Ink.gain).fixedSize()
                    .accessibilityLabel("\(Num.change(change)) seit dem Start")
            }
        }
    }

    private func hint(_ text: String) -> some View {
        Text(text).foregroundStyle(Ink.soft).fixedSize(horizontal: false, vertical: true)
    }

    private func record(_ m: Mark, beaten: Bool) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(m.big(e)).font(.tall(56)).lineLimit(1).minimumScaleFactor(0.6)
            Text([beaten ? "Rekord" : "Bester Satz", day(m.day), m.detail(e)].filter { !$0.isEmpty }.joined(separator: ", "))
                .font(.subheadline).foregroundStyle(Ink.soft).fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }

    private func day(_ d: Day) -> String { d.ymd.y == store.today.ymd.y ? d.dayMonth : d.full }

    private func row(_ d: Day, _ log: ExerciseLog, record: Bool) -> some View {
        let level = log.sets.last?.level ?? 0
        let extra = [e.kind != .weight && level > 0 && e.levels.indices.contains(level) ? e.levels[level] : "",
                     log.light == true ? "locker" : "", log.pain == true ? "Schulter hat gezwickt" : ""].filter { !$0.isEmpty }.joined(separator: ", ")
        return HStack(alignment: .firstTextBaseline, spacing: 12) {
            VStack(alignment: .leading, spacing: 1) {
                Text(day(d))
                if !extra.isEmpty { Text(extra).font(.footnote).foregroundStyle(Ink.soft) }
            }
            Spacer(minLength: 0)
            Text(RecordBook.sets(log)).monospacedDigit().foregroundStyle(record ? Ink.gain : .white).multilineTextAlignment(.trailing)
        }
        .padding(.vertical, 12)
        .frame(minHeight: 50)
        .accessibilityElement(children: .combine)
        .accessibilityValue(record ? "Rekord" : "")
    }
}

/// Ruhige Linie über alle Trainings, der Punkt in Pfirsich ist der Rekord
private struct Curve: View {
    var points: [Strength.Point]
    var mark: Day?

    var body: some View {
        VStack(spacing: 6) {
            GeometryReader { g in
                let p = place(g.size)
                Path { $0.addLines(p) }
                    .stroke(Color.white.opacity(0.8), style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                if let l = p.last { dot(.white, 7).position(l) }
                if let i = points.lastIndex(where: { $0.day == mark }) { dot(Ink.gain, 10).position(p[i]) }
            }
            .frame(height: 96)
            HStack {
                Text(points[0].day.dayMonth)
                Spacer()
                Text(points[points.count - 1].day.dayMonth)
            }
            .font(.footnote).foregroundStyle(Ink.soft)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Verlauf über \(points.count) Trainings, vom \(points[0].day.dayMonth) bis \(points[points.count - 1].day.dayMonth)")
    }

    private func dot(_ color: Color, _ size: CGFloat) -> some View { Circle().fill(color).frame(width: size, height: size) }

    private func place(_ size: CGSize) -> [CGPoint] {
        let lo = points.map(\.value).min() ?? 0, hi = points.map(\.value).max() ?? 1
        let first = points[0].day, days = max(1, points[points.count - 1].day - first)
        return points.map { q in
            // Ohne Veränderung liegt die Linie in der Mitte
            let y = hi - lo < 0.0001 ? 0.5 : (q.value - lo) / (hi - lo)
            return CGPoint(x: 5 + (size.width - 10) * CGFloat(q.day - first) / CGFloat(days), y: 6 + (size.height - 12) * CGFloat(1 - y))
        }
    }
}

// MARK: Neue Rekorde

/// Steht nach dem Training ganz oben
struct NewRecords: View {
    var records: [Record]
    @State private var felt = false

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(records.count == 1 ? "Neuer Rekord" : "Neue Rekorde").font(.title3.weight(.semibold)).foregroundStyle(Ink.gain)
                .accessibilityAddTraits(.isHeader)
            ForEach(records.prefix(3)) { one($0) }
            if records.count > 3 {
                Text("Auch neu bei \(rest).").font(.subheadline).foregroundStyle(Ink.soft).fixedSize(horizontal: false, vertical: true)
            }
        }
        .sensoryFeedback(.impact(weight: .heavy, intensity: 1), trigger: felt)
        .task {
            // Erst nach dem Haken auf dem Berg, sonst geht es darin unter
            try? await Task.sleep(for: .milliseconds(1500))
            if !Task.isCancelled { felt = true }
        }
    }

    private var rest: String {
        let n = records.dropFirst(3).map { Library.get($0.exercise).name }
        return n.count > 1 ? n.dropLast().joined(separator: ", ") + " und " + n[n.count - 1] : n.joined()
    }

    private func one(_ r: Record) -> some View {
        let e = Library.get(r.exercise), detail = r.new.detail(e)
        let now = Text(r.new.big(e)).font(.tall(42)).foregroundStyle(Ink.gain).lineLimit(1)
        let old = Text(r.old.before(e, r.new)).font(.subheadline).foregroundStyle(Ink.soft)
        return VStack(alignment: .leading, spacing: 0) {
            Text(e.name).font(.body.weight(.semibold))
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: 12) { now; old.lineLimit(1) }
                VStack(alignment: .leading, spacing: 0) { now.minimumScaleFactor(0.6); old }
            }
            if !detail.isEmpty { Text(detail).font(.footnote).foregroundStyle(Ink.soft) }
        }
        .accessibilityElement(children: .combine)
    }
}

// MARK: Verlauf

/// Die Zeile unten im Training, die zu allen alten Trainings führt
struct HistoryRow: View {
    @Environment(AppStore.self) private var store
    @State private var open = false

    var body: some View {
        let n = store.data.sessions.count
        Button { open = true } label: {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Alle Trainings").font(.body.weight(.semibold))
                    Text(n == 0 ? "Noch keins. Nach dem ersten steht es hier." : n == 1 ? "Eins bisher" : "\(n) bisher")
                        .font(.subheadline).foregroundStyle(Ink.soft).multilineTextAlignment(.leading)
                }
                Spacer(minLength: 8)
                Image(systemName: "chevron.right").font(.system(size: 14, weight: .semibold)).foregroundStyle(Ink.faint)
            }
            .frame(minHeight: 72)
            .overlay(alignment: .top) { Hairline() }
            .overlay(alignment: .bottom) { Hairline() }
        }
        .buttonStyle(RowButton())
        .accessibilityElement(children: .combine)
        .sheet(isPresented: $open) { HistorySheet() }
        .onAppear { if let w = Demo.value("-open"), w == "history" || w == "past" { open = true } }
    }
}

/// Alle Trainings, das neueste oben
struct HistorySheet: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var path: [UUID] = []

    var body: some View {
        let book = RecordBook(store.data.sessions), months = RecordBook.months(store.data.sessions)
        NavigationStack(path: $path) {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    Text("Verlauf").font(.largeTitle.weight(.bold)).accessibilityAddTraits(.isHeader)
                    if months.isEmpty {
                        Text("Noch kein Training. Nach dem ersten steht es hier, mit allen Sätzen.")
                            .foregroundStyle(Ink.soft).fixedSize(horizontal: false, vertical: true).padding(.top, 12)
                    }
                    ForEach(months, id: \.title) { m in
                        Section_(title: m.title).padding(.top, 28).padding(.bottom, 6)
                        ForEach(m.sessions) { s in
                            NavigationLink(value: s.id) { row(s, book.bySession[s.id]?.count ?? 0) }.buttonStyle(RowButton())
                            if s.id != m.sessions.last?.id { Hairline(inset: 56) }
                        }
                    }
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 40)
            }
            .scrollIndicators(.hidden)
            .background(.black)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Fertig") { dismiss() } } }
            .toolbarBackground(.hidden, for: .navigationBar)
            .navigationDestination(for: UUID.self) { SessionView(id: $0) }
        }
        .onAppear {
            // Fürs Bild: das neueste Training mit Rekord
            if Demo.value("-open") == "past", let s = RecordBook.ordered(store.data.sessions).last(where: { book.bySession[$0.id] != nil }) ?? store.data.sessions.last { path = [s.id] }
        }
    }

    private func row(_ s: Session, _ records: Int) -> some View {
        let sets = s.logs.reduce(0) { $0 + $1.sets.count }
        return HStack(spacing: 16) {
            VStack(spacing: 0) {
                Text("\(s.day.ymd.d)").font(.tall(30))
                Text(s.day.shortName).font(.footnote).foregroundStyle(Ink.soft)
            }
            .frame(width: 40)
            VStack(alignment: .leading, spacing: 1) {
                Text(s.focus.title).font(.body.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.8)
                Text("\(s.minutes) Minuten, \(sets == 1 ? "1 Satz" : "\(sets) Sätze")").font(.subheadline).foregroundStyle(Ink.soft)
                if records > 0 { Text(records == 1 ? "1 Rekord" : "\(records) Rekorde").font(.subheadline.weight(.semibold)).foregroundStyle(Ink.gain) }
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right").font(.system(size: 14, weight: .semibold)).foregroundStyle(Ink.faint)
        }
        .padding(.vertical, 10)
        .frame(minHeight: 72)
        .accessibilityElement(children: .combine)
    }
}

/// Ein altes Training mit allen Sätzen
struct SessionView: View {
    var id: UUID
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var asking = false

    var body: some View {
        ScrollView {
            if let s = store.data.sessions.first(where: { $0.id == id }) { content(s) }
        }
        .scrollIndicators(.hidden)
        .background(.black)
        .toolbarBackground(.hidden, for: .navigationBar)
        .confirmationDialog("Dieses Training löschen?", isPresented: $asking, titleVisibility: .visible) {
            Button("Löschen", role: .destructive) {
                dismiss()
                store.update { $0.remove(session: id) }
            }
        } message: {
            Text("Es verschwindet aus dem Verlauf und aus deinen Rekorden. Zurückholen geht nicht.")
        }
    }

    private func content(_ s: Session) -> some View {
        let records = RecordBook(store.data.sessions).bySession[s.id] ?? []
        let sets = s.logs.reduce(0) { $0 + $1.sets.count }
        return VStack(alignment: .leading, spacing: 0) {
            Text(s.focus.title).font(.title.weight(.bold)).accessibilityAddTraits(.isHeader)
            Text("\(s.day.longName), \(s.day.full), \(s.place == .dad ? "bei Papa" : "zuhause")\(s.light == true ? ", locker" : "")")
                .foregroundStyle(Ink.soft).fixedSize(horizontal: false, vertical: true).padding(.top, 2)
            HStack(alignment: .top, spacing: 32) {
                Figures(value: "\(s.minutes)", label: s.minutes == 1 ? "Minute" : "Minuten")
                Figures(value: "\(sets)", label: sets == 1 ? "Satz" : "Sätze")
            }
            .padding(.top, 20)
            .padding(.bottom, 18)
            ForEach(Array(s.logs.enumerated()), id: \.offset) { _, log in
                Hairline()
                exercise(log, records.first { $0.exercise == log.id })
            }
            Hairline()
            Button("Training löschen") { asking = true }.buttonStyle(SolidButton(quiet: true)).padding(.top, 28)
        }
        .padding(.horizontal, 24)
        .padding(.bottom, 40)
    }

    private func exercise(_ log: ExerciseLog, _ record: Record?) -> some View {
        let e = Library.get(log.id), level = log.sets.last?.level ?? 0
        let step = e.kind != .weight && level > 0 && e.levels.indices.contains(level) ? e.levels[level] : e.kind == .weight ? e.note : ""
        return VStack(alignment: .leading, spacing: 2) {
            Text(e.name).font(.body.weight(.semibold))
            Text(RecordBook.sets(log)).font(.tall(27)).fixedSize(horizontal: false, vertical: true)
            if !step.isEmpty { Text(step).font(.subheadline).foregroundStyle(Ink.soft) }
            if let record { Text("Rekord: \(record.new.text(e))").font(.subheadline.weight(.semibold)).foregroundStyle(Ink.gain) }
            if log.pain == true { Text("Schulter hat gezwickt").font(.subheadline).foregroundStyle(Ink.soft) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 14)
        .accessibilityElement(children: .combine)
    }
}
