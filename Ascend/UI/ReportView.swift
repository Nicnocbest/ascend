import SwiftUI

struct ReportView: View {
    @Environment(AppStore.self) private var store
    @State private var back = 0

    private var monday: Day { store.today.weekStart - 7 * back }
    /// Letzter gezeigter Tag: heute oder der Sonntag einer vergangenen Woche
    private var shown: Day { min(store.today, monday + 6) }
    private var earliest: Day { store.data.startDay.weekStart }

    var body: some View {
        let r = Report.week(store.data, monday: monday, today: shown)
        let health = HealthBaseline.reading(store.data, today: store.today)
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                ScreenTitle("Report")
                pager
                Text(r.lead).font(.title2.weight(.semibold)).padding(.top, 10).fixedSize(horizontal: false, vertical: true)
                HabitGrid(monday: monday).padding(.top, 22)
                if back == 0, health.level == .alert { early(health).padding(.top, 30) }
                if back == 0 { RecapCard().padding(.top, 30) }
                sets
                climb
                changed(r.changed)
                sleep(r.sleep)
                pulse(r.pulse)
                posture(r.posture)
                // Steht oben schon die weiße Karte oder bist du krank gemeldet, braucht es die Zeile nicht
                if back == 0, health.level != .alert, !store.form.sick {
                    WarnRow().padding(.vertical, 6).overlay(alignment: .top) { Hairline() }.overlay(alignment: .bottom) { Hairline() }.padding(.top, 34)
                }
                if back == 0 { ahead(r).padding(.top, 42) }
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 36)
            .animation(.snappy, value: back)
        }
        .scrollIndicators(.hidden)
        .modifier(DemoScroll())
        .modifier(TopEdge())
        .background(.black)
    }

    // MARK: Woche wählen

    private var pager: some View {
        HStack(spacing: 8) {
            Text("Woche \(monday.isoWeek), \(monday.short) bis \((monday + 6).short)").foregroundStyle(Ink.soft)
            Spacer()
            arrow("chevron.left", "Woche davor", monday > earliest) { back += 1 }
            arrow("chevron.right", "Woche danach", back > 0) { back -= 1 }
        }
        .frame(minHeight: 44)
        .sensoryFeedback(.selection, trigger: back)
    }

    /// Geht es in eine Richtung nicht weiter, ist der Pfeil blass. In der allerersten Woche sind beide weg.
    private func arrow(_ icon: String, _ name: String, _ on: Bool, _ run: @escaping () -> Void) -> some View {
        Button(action: run) {
            Image(systemName: icon).font(.system(size: 15, weight: .semibold)).frame(width: 40, height: 40)
                .glassEffect(.regular.interactive(), in: .circle).contentShape(.circle)
        }
        .buttonStyle(.plain)
        .disabled(!on)
        .opacity(on ? 1 : monday > earliest || back > 0 ? 0.3 : 0)
        .accessibilityHidden(!on)
        .accessibilityLabel(name)
    }

    /// Überschrift mit dem Wert rechts und einem Satz darunter
    private func head(_ title: String, _ value: String, _ note: String = "") -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Section_(title: title)
                if !value.isEmpty { Text(value).font(.tall(34)).contentTransition(.numericText()) }
            }
            if !note.isEmpty { Text(note).font(.subheadline).foregroundStyle(Ink.soft).fixedSize(horizontal: false, vertical: true) }
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: Krank werden?

    /// Nur kurz, denn alles Weitere steht auf der Seite dahinter
    private func early(_ r: HealthBaseline.Reading) -> some View {
        Button { Way.shared.open = .warn } label: {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(r.title).font(.headline)
                    Text(r.facts).font(.subheadline).opacity(0.75)
                }
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.right").font(.system(size: 14, weight: .semibold)).opacity(0.4)
            }
            .foregroundStyle(.black)
            .padding(20)
            .background(.white, in: .rect(cornerRadius: 26))
        }
        .buttonStyle(RowButton())
    }

    // MARK: Sätze pro Woche

    @ViewBuilder private var sets: some View {
        let weeks = Report.load(store.data, shown: shown, today: store.today)
        if let now = weeks.first(where: { $0.monday == monday }) {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Section_(title: "Sätze pro Woche")
                    Text("\(now.done)").font(.tall(34)).contentTransition(.numericText())
                    if now.planned > now.done { Text("von \(now.planned)").font(.subheadline).foregroundStyle(Ink.soft) }
                }
                .accessibilityElement(children: .combine)
                WeekBars(weeks: weeks, shown: monday, here: store.today.weekStart).padding(.top, 16)
                if back == 0 {
                    Text("Gestrichelt ist geplant. Jede Woche kommt etwas dazu, jede fünfte ist leicht.")
                        .font(.footnote).foregroundStyle(Ink.soft).fixedSize(horizontal: false, vertical: true).padding(.top, 12)
                }
            }
            .padding(.top, 42)
        }
    }

    // MARK: Höhenmeter

    @ViewBuilder private var climb: some View {
        let c = Climb(store.data, today: store.today), gained = c.week(monday)
        if gained > 0 {
            Button { Way.shared.open = .level } label: {
                VStack(alignment: .leading, spacing: 0) {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text("Höhenmeter").font(.title3.weight(.semibold))
                        Image(systemName: "chevron.right").font(.system(size: 14, weight: .semibold)).foregroundStyle(Ink.faint)
                        Spacer(minLength: 8)
                        Text(Climb.digits(gained)).font(.tall(34)).contentTransition(.numericText())
                    }
                    Text(back == 0 ? "\(c.line) bis \(c.leg.toward)." : "So viel ging es in dieser Woche hoch.").font(.subheadline).foregroundStyle(Ink.soft).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                }
            }
            .buttonStyle(RowButton())
            .accessibilityHint("Zeigt Level, Serien, Kraft und Abzeichen")
            .padding(.top, 42)
        }
    }

    // MARK: Das hat sich getan

    @ViewBuilder private func changed(_ groups: [ReportGroup]) -> some View {
        if !groups.isEmpty {
            VStack(alignment: .leading, spacing: 24) {
                Section_(title: "Das hat sich getan")
                ForEach(groups) { g in
                    VStack(alignment: .leading, spacing: 0) {
                        Text(g.title).font(.subheadline).foregroundStyle(Ink.soft).padding(.bottom, 4)
                        ForEach(g.lines) { l in
                            Hairline()
                            ReportRow(line: l)
                        }
                        if g.more > 0 {
                            Hairline()
                            Text(g.more == 1 ? "und eine weitere Übung" : "und \(g.more) weitere Übungen").font(.subheadline).foregroundStyle(Ink.soft).padding(.top, 12)
                        }
                    }
                }
            }
            .padding(.top, 42)
        }
    }

    // MARK: Nächte

    /// Gibt es überhaupt schon Nächte? Sonst steht oben, wie du die Fitbit verbindest.
    private func known(_ k: KeyPath<HealthDay, Double?>) -> Bool { store.data.health.values.contains { $0[keyPath: k] != nil } }

    @ViewBuilder private func sleep(_ line: ReportLine?) -> some View {
        if known(\.sleep) {
            Button { Way.shared.open = .sleep } label: {
                VStack(alignment: .leading, spacing: 0) {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text("Schlaf").font(.title3.weight(.semibold))
                        Image(systemName: "chevron.right").font(.system(size: 14, weight: .semibold)).foregroundStyle(Ink.faint)
                        Spacer(minLength: 8)
                        if let line { Text(line.value).font(.tall(34)).contentTransition(.numericText()) }
                    }
                    Text(line?.note ?? "Aus dieser Woche ist keine Nacht bekannt.").font(.subheadline).foregroundStyle(Ink.soft).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                    if line != nil {
                        SleepBars(monday: monday, today: store.today) { store.data.health[$0.iso]?.sleep }.padding(.top, 18)
                        Text("Ab der Linie ist es genug: 8 Stunden.").font(.footnote).foregroundStyle(Ink.soft).padding(.top, 12)
                    }
                }
            }
            .buttonStyle(RowButton())
            .accessibilityHint("Zeigt alle Nächte und deine Schlafenszeit")
            .padding(.top, 42)
        }
    }

    /// Ein Satz reicht, der Rest steht auf der Seite dahinter
    @ViewBuilder private func posture(_ line: ReportLine?) -> some View {
        if let line {
            Button { Way.shared.open = .posture } label: {
                VStack(alignment: .leading, spacing: 0) {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(line.text).font(.title3.weight(.semibold))
                        Image(systemName: "chevron.right").font(.system(size: 14, weight: .semibold)).foregroundStyle(Ink.faint)
                        Spacer(minLength: 8)
                        Text(line.value).font(.tall(34)).contentTransition(.numericText())
                    }
                    Text(line.note).font(.subheadline).foregroundStyle(Ink.soft).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                }
            }
            .buttonStyle(RowButton())
            .accessibilityHint("Zeigt heute und die letzten 7 Tage")
            .padding(.top, 42)
        }
    }

    @ViewBuilder private func pulse(_ line: ReportLine?) -> some View {
        let first = shown - 34
        let points = (0..<35).compactMap { i -> PulseCurve.Point? in
            let d = first + i
            return store.data.health[d.iso]?.restingHR.map { PulseCurve.Point(day: d, value: $0) }
        }
        if points.count >= 3 {
            let range = HealthBaseline.restingRange(store.data, before: shown)
            VStack(alignment: .leading, spacing: 0) {
                head("Ruhepuls", line?.value ?? "", line?.note ?? "Aus dieser Woche ist kein Wert bekannt.")
                PulseCurve(points: points, first: first, last: shown, range: range).frame(height: 118).padding(.top, 18)
                HStack {
                    Text(first.short)
                    Spacer()
                    Text(shown == store.today ? "heute" : shown.short)
                }
                .font(.caption2).foregroundStyle(Ink.soft).padding(.top, 7).accessibilityHidden(true)
                if let range {
                    Text("Zwischen \(Num.de(range.low, 0)) und \(Num.de(range.high, 0)) ist für dich normal.").font(.footnote).foregroundStyle(Ink.soft).padding(.top, 12)
                }
            }
            .padding(.top, 42)
        }
    }

    // MARK: Was ansteht

    private func ahead(_ r: WeekReport) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Section_(title: "Was ansteht")
            AheadStrip(days: r.ahead).padding(.top, 16)
            if !r.next.isEmpty {
                VStack(spacing: 0) {
                    ForEach(r.next) { l in
                        Hairline()
                        ReportRow(line: l)
                    }
                }
                .padding(.top, 18)
            }
        }
    }
}

/// Links, worum es geht, rechts der Wert in hohen Ziffern. Zuwachs leuchtet.
struct ReportRow: View {
    var line: ReportLine

    var body: some View {
        HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 2) {
                Text(line.text).font(.body.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.8)
                if !line.note.isEmpty { Text(line.note).font(.subheadline).foregroundStyle(Ink.soft).fixedSize(horizontal: false, vertical: true) }
            }
            Spacer(minLength: 8)
            if !line.value.isEmpty {
                Text(line.value).font(.tall(30)).foregroundStyle(line.tone == .better ? Ink.gain : .white).lineLimit(1)
            } else if line.tone == .attention {
                Image(systemName: "exclamationmark.circle").font(.system(size: 20)).foregroundStyle(Ink.soft)
            }
        }
        .padding(.vertical, line.note.isEmpty ? 4 : 12)
        .frame(minHeight: 52)
        .accessibilityElement(children: .combine)
    }
}

/// Sätze pro Woche. Weiß ist diese Woche, gestrichelt ist noch geplant.
private struct WeekBars: View {
    var weeks: [WeekLoad]
    var shown: Day
    var here: Day
    private let full = 108.0

    var body: some View {
        HStack(alignment: .bottom, spacing: 8) {
            ForEach(weeks) { w in column(w) }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
    }

    private var top: Double { Double(max(1, weeks.map(\.planned).max() ?? 1)) }

    private func column(_ w: WeekLoad) -> some View {
        let now = w.monday == shown, open = w.planned > w.done
        return VStack(spacing: 7) {
            Text("\(w.planned)").font(.caption.weight(.semibold)).monospacedDigit().foregroundStyle(now ? .white : Ink.soft)
            ZStack(alignment: .bottom) {
                if open { outline(w, now) }
                if w.done > 0 { bar(w, now) }
            }
            .frame(minHeight: 4)
            Text(w.light ? "leicht" : w.monday.short).font(.caption2).foregroundStyle(now ? .white : Ink.soft).lineLimit(1).minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity)
    }

    private func outline(_ w: WeekLoad, _ now: Bool) -> some View {
        RoundedRectangle(cornerRadius: 8, style: .continuous)
            .strokeBorder(Color.white.opacity(now ? 0.7 : 0.26), style: StrokeStyle(lineWidth: 1.4, dash: [3, 3.5]))
            .frame(height: max(16, full * Double(w.planned) / top))
    }

    private func bar(_ w: WeekLoad, _ now: Bool) -> some View {
        let shade = now ? [Color.white, Color.white] : [Color.white.opacity(0.42), Color.white.opacity(0.14)]
        return RoundedRectangle(cornerRadius: 8, style: .continuous)
            .fill(LinearGradient(colors: shade, startPoint: .top, endPoint: .bottom))
            .frame(height: max(8, full * Double(w.done) / top))
            .shadow(color: now ? Ink.gain.opacity(0.75) : .clear, radius: 12)
    }

    private var spoken: String {
        weeks.map { w in
            let name = w.monday == here ? "Diese Woche" : "Woche ab \(w.monday.dayMonth)"
            return w.planned > w.done ? "\(name): \(w.done) von \(w.planned) Sätzen" : "\(name): \(w.done) Sätze"
        }
        .joined(separator: ". ")
    }
}

/// Die sieben Nächte der Woche, jede mit ihrem Wert
private struct SleepBars: View {
    var monday: Day
    var today: Day
    var hours: (Day) -> Double?
    private let full = 112.0, foot = 22.0

    var body: some View {
        let days = (0..<7).map { monday + $0 }
        let top = max(9, days.compactMap(hours).max() ?? 0)
        HStack(alignment: .bottom, spacing: 8) {
            ForEach(days, id: \.index) { d in column(d, hours(d), top) }
        }
        .overlay(alignment: .bottom) {
            Path { p in p.move(to: CGPoint(x: 0, y: 0.5)); p.addLine(to: CGPoint(x: 1000, y: 0.5)) }
                .stroke(Color.white.opacity(0.45), style: StrokeStyle(lineWidth: 1, dash: [3, 4]))
                .frame(height: 1).clipped()
                .padding(.bottom, foot + full * 8 / top)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken(days))
    }

    private func column(_ d: Day, _ h: Double?, _ top: Double) -> some View {
        VStack(spacing: 0) {
            if let h {
                let good = h >= 7.95
                // Der Wert steht im Balken, damit ihn die Ziellinie nicht durchstreicht
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(LinearGradient(colors: good ? [Color.white, Color.white.opacity(0.82)] : [Color.white.opacity(0.5), Color.white.opacity(0.2)], startPoint: .top, endPoint: .bottom))
                    .frame(height: max(26, full * h / top))
                    .overlay(alignment: .top) {
                        Text(Num.hours(h)).font(.caption.weight(.semibold)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
                            .foregroundStyle(good ? Color.black : Color.white).padding(.top, 6)
                    }
            } else {
                // Nacht noch offen oder unbekannt
                Circle().fill(Color.white.opacity(d > today ? 0.12 : 0.3)).frame(width: 4, height: 4).padding(.bottom, 3)
            }
            Text(d.shortName).font(.caption2).foregroundStyle(d == today ? .white : Ink.soft).frame(height: foot, alignment: .bottom)
        }
        .frame(maxWidth: .infinity)
    }

    private func spoken(_ days: [Day]) -> String {
        days.compactMap { d in hours(d).map { "\(d.longName) \(Num.hours($0)) Stunden" } }.joined(separator: ", ")
    }
}

/// Ruhepuls der letzten fünf Wochen, dahinter dein normaler Bereich
private struct PulseCurve: View {
    struct Point { var day: Day; var value: Double }
    var points: [Point]
    var first: Day
    var last: Day
    var range: HealthBaseline.Range?

    var body: some View {
        let v = points.map(\.value)
        let low = min(v.min() ?? 50, range?.low ?? 200) - 1.5
        let high = max(v.max() ?? 60, range?.high ?? 0) + 1.5
        Canvas { c, size in
            let wide = Double(size.width) - 12, tall = Double(size.height), days = Double(max(1, last - first))
            func y(_ value: Double) -> Double { tall * (1 - (value - low) / max(1, high - low)) }
            func spot(_ p: Point) -> CGPoint { CGPoint(x: wide * Double(p.day - first) / days + 2, y: y(p.value)) }
            if let r = range {
                let band = CGRect(x: 0, y: y(r.high), width: Double(size.width), height: y(r.low) - y(r.high))
                c.fill(Path(roundedRect: band, cornerRadius: 10, style: .continuous), with: .color(.white.opacity(0.10)))
            }
            var line = Path()
            var before: Point?
            for p in points {
                let to = spot(p)
                if let b = before, p.day - b.day <= 3 {
                    let from = spot(b), middle = (from.x + to.x) / 2
                    line.addCurve(to: to, control1: CGPoint(x: middle, y: from.y), control2: CGPoint(x: middle, y: to.y))
                } else {
                    line.move(to: to)
                }
                before = p
            }
            c.stroke(line, with: .color(.white), style: StrokeStyle(lineWidth: 2.2, lineCap: .round, lineJoin: .round))
            if let l = points.last {
                let q = spot(l)
                c.fill(Path(ellipseIn: CGRect(x: q.x - 4.5, y: q.y - 4.5, width: 9, height: 9)), with: .color(.white))
            }
        }
        .accessibilityHidden(true)
    }
}

/// Die nächsten sieben Tage
private struct AheadStrip: View {
    var days: [DayPlan]

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            ForEach(days) { d in
                VStack(spacing: 6) {
                    Text(d.day.shortName).font(.footnote.weight(.semibold)).foregroundStyle(Ink.soft)
                    mark(d).frame(width: 40, height: 40).background(Color.white.opacity(d.focus == nil ? 0 : 0.11), in: .rect(cornerRadius: 13))
                    Text(d.focus?.short ?? d.kind.label).font(.caption2.weight(.semibold)).foregroundStyle(d.focus == nil ? Ink.soft : .white).lineLimit(1).minimumScaleFactor(0.7)
                    DayMarks(plan: d)
                }
                .frame(maxWidth: .infinity)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(spoken(d))
            }
        }
        .padding(.horizontal, -4)
    }

    @ViewBuilder private func mark(_ d: DayPlan) -> some View {
        switch d.kind {
        case .training, .both: Image(systemName: "dumbbell").font(.system(size: 16))
        case .football: Image(systemName: "soccerball").font(.system(size: 17)).foregroundStyle(Ink.soft)
        case .rest: Capsule().fill(Ink.faint).frame(width: 12, height: 2)
        }
    }

    private func spoken(_ d: DayPlan) -> String {
        var t = "\(d.day.longName): \(d.focus?.title ?? d.kind.label)"
        if d.kind == .both { t += " und Fußball" }
        if d.place == .dad { t += ", bei Papa" }
        return t
    }
}

/// Foto, Training und Kreatin auf einen Blick
struct HabitGrid: View {
    var monday: Day
    @Environment(AppStore.self) private var store

    var body: some View {
        let days = (0..<7).map { monday + $0 }
        VStack(spacing: 11) {
            HStack(spacing: 0) {
                Color.clear.frame(width: 78, height: 1)
                ForEach(days, id: \.index) { d in
                    Text(d.shortName).font(.footnote.weight(.semibold)).foregroundStyle(d == store.today ? .white : Ink.soft).frame(maxWidth: .infinity)
                }
            }
            .accessibilityHidden(true)
            line("Foto", days) { store.data.hasFace(on: $0) }
            line("Training", days, rest: { !store.data.week[$0.weekday].trains }) { store.data.session(on: $0) != nil }
            line("Kreatin", days) { store.data.checks[$0.iso]?.creatine == true }
            if store.data.care != nil { line("Pflege", days) { Ascent.cared(store.data, $0) } }
        }
    }

    private func line(_ name: String, _ days: [Day], rest: @escaping (Day) -> Bool = { _ in false }, _ done: @escaping (Day) -> Bool) -> some View {
        let hit = days.filter(done).map(\.longName).joined(separator: ", ")
        return HStack(spacing: 0) {
            Text(name).font(.subheadline).frame(width: 78, alignment: .leading)
            // An kranken Tagen fehlt nichts, da ist einfach Pause
            ForEach(days, id: \.index) { d in dot(done(d), rest(d) || Sick.on(store.data, d, today: store.today), d).frame(maxWidth: .infinity) }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(hit.isEmpty ? "\(name): noch nicht" : "\(name): \(hit)")
    }

    @ViewBuilder private func dot(_ on: Bool, _ rest: Bool, _ d: Day) -> some View {
        ZStack {
            if on {
                Circle().fill(.white)
                Image(systemName: "checkmark").font(.system(size: 11, weight: .bold)).foregroundStyle(.black)
            } else if d < store.data.startDay {
                // Da gab es die App noch nicht, also ist auch nichts verpasst
                Circle().fill(Color.white.opacity(0.16)).frame(width: 4, height: 4)
            } else if rest {
                Capsule().fill(Ink.faint).frame(width: 9, height: 2)
            } else if d == store.today {
                Circle().strokeBorder(Color.white.opacity(0.5), lineWidth: 1.6)
            } else {
                Circle().fill(Color.white.opacity(d < store.today ? 0.2 : 0.09))
            }
        }
        .frame(width: 26, height: 26)
    }
}
