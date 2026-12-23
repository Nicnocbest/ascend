import Charts
import SwiftUI

struct ReportView: View {
    @Environment(AppStore.self) private var store
    @State private var back = 0

    private var monday: Day { store.today.weekStart - 7 * back }
    private var shown: Day { min(store.today, monday + 6) }
    private var earliest: Day { store.data.startDay.weekStart }

    var body: some View {
        let r = Report.week(store.data, monday: monday, today: shown)
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                ScreenTitle("Report")
                HStack {
                    Text("Woche \(monday.isoWeek), \(monday.short) bis \((monday + 6).short)").foregroundStyle(Ink.soft)
                    Spacer()
                    arrow("chevron.left", "Woche davor", monday > earliest) { back += 1 }
                    arrow("chevron.right", "Woche danach", back > 0) { back -= 1 }
                }
                Text(r.lead).font(.title2.weight(.semibold)).padding(.top, 8).fixedSize(horizontal: false, vertical: true)
                HabitGrid(monday: monday).padding(.top, 24)

                if back == 0 { early.padding(.top, 30) }
                volume.padding(.top, 38)
                sleep.padding(.top, 38)
                pulse.padding(.top, 38)

                if !r.changed.isEmpty {
                    Section_(title: "Das hat sich getan").padding(.top, 38)
                    lines(r.changed)
                }
                if back == 0, !r.next.isEmpty {
                    Section_(title: "Was ansteht").padding(.top, 34)
                    lines(r.next)
                }
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 32)
            .animation(.snappy, value: back)
        }
        .scrollIndicators(.hidden)
        .modifier(DemoScroll())
        .modifier(TopEdge())
        .background(.black)
    }

    private func arrow(_ icon: String, _ name: String, _ on: Bool, _ run: @escaping () -> Void) -> some View {
        Button(action: run) { Image(systemName: icon).font(.system(size: 15, weight: .semibold)).frame(width: 40, height: 40).glassEffect(.regular.interactive(), in: .circle).contentShape(.circle) }
            .buttonStyle(.plain).disabled(!on).opacity(on ? 1 : 0.3).accessibilityLabel(name)
    }

    private func lines(_ l: [ReportLine]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            ForEach(l) { i in
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    Image(systemName: i.tone == .better ? "arrow.up" : i.tone == .attention ? "exclamationmark" : "circle.fill")
                        .font(.system(size: i.tone == .neutral ? 5 : 13, weight: .bold))
                        .foregroundStyle(i.tone == .better ? Ink.gain : i.tone == .attention ? .white : Ink.faint)
                        .frame(width: 16)
                    Text(i.text).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(.top, 12)
    }

    // MARK: Krank werden?

    private var early: some View {
        let r = HealthBaseline.reading(store.data, today: store.today)
        let loud = r.level == .alert
        return VStack(alignment: .leading, spacing: 5) {
            Text(r.title).font(.headline)
            Text(r.detail).font(.subheadline).opacity(0.75).fixedSize(horizontal: false, vertical: true)
            if r.level == .learning, r.missing > 0 {
                HStack(spacing: 4) {
                    ForEach(0..<HealthBaseline.needed, id: \.self) { i in
                        Capsule().fill(i < HealthBaseline.needed - r.missing ? Color.white : Color.white.opacity(0.2)).frame(height: 4)
                    }
                }
                .padding(.top, 8)
                .accessibilityHidden(true)
            }
        }
        .foregroundStyle(loud ? Color.black : .white)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(18)
        .background(loud ? Color.white : Ink.fill, in: .rect(cornerRadius: 24))
    }

    // MARK: Verlauf

    /// Wie viel du pro Woche trainierst. Soll wachsen, mit einer leichten Woche dazwischen.
    @ViewBuilder private var volume: some View {
        let v = Volume.weeks(store.data, until: shown)
        if v.count >= 2, let last = v.last {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .firstTextBaseline) {
                    Section_(title: "Sätze pro Woche")
                    Text("\(last.sets)").font(.tall(34)).contentTransition(.numericText())
                }
                HStack(alignment: .bottom, spacing: 8) {
                    let top = Double(max(1, v.map(\.sets).max() ?? 1))
                    ForEach(v) { w in
                        let now = w.monday == last.monday
                        VStack(spacing: 7) {
                            Text("\(w.sets)").font(.caption.weight(.semibold)).foregroundStyle(now ? .white : Ink.soft).monospacedDigit()
                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                .fill(LinearGradient(colors: now ? [.white, .white] : [.white.opacity(0.42), .white.opacity(0.14)], startPoint: .top, endPoint: .bottom))
                                .frame(height: max(4, 104 * Double(w.sets) / top))
                                .shadow(color: now ? Ink.gain.opacity(0.75) : .clear, radius: 12)
                            Text(w.light ? "leicht" : w.monday.short).font(.caption2).foregroundStyle(now ? .white : Ink.soft).lineLimit(1).minimumScaleFactor(0.7)
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
                .frame(height: 152, alignment: .bottom)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Sätze pro Woche: \(v.map { "\($0.sets)" }.joined(separator: ", "))")
            }
        }
    }

    private struct Night: Identifiable { var day: Day; var value: Double; var id: Int { day.index } }

    private func values(_ days: Int, _ k: KeyPath<HealthDay, Double?>) -> [Night] {
        (0..<days).reversed().compactMap { i in store.data.health[(shown - i).iso]?[keyPath: k].map { Night(day: shown - i, value: $0) } }
    }

    @ViewBuilder private var sleep: some View {
        let v = values(14, \.sleep)
        if v.count >= 2 {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .firstTextBaseline) {
                    Section_(title: "Schlaf")
                    Text(Num.hours(v.map(\.value).reduce(0, +) / Double(v.count))).font(.tall(34)).accessibilityLabel("Im Schnitt \(Num.hours(v.map(\.value).reduce(0, +) / Double(v.count))) Stunden")
                }
                Chart(v) { n in
                    BarMark(x: .value("Tag", n.day.date, unit: .day), y: .value("Stunden", n.value), width: .fixed(12))
                        .foregroundStyle(LinearGradient(colors: n.day >= monday ? [.white, .white.opacity(0.75)] : [.white.opacity(0.42), .white.opacity(0.18)], startPoint: .top, endPoint: .bottom)).clipShape(.capsule)
                    RuleMark(y: .value("Ziel", 8)).foregroundStyle(Color.white.opacity(0.4)).lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 4]))
                }
                .chartYScale(domain: 0...max(8.6, (v.map(\.value).max() ?? 8) + 0.3))
                .chartYAxis { AxisMarks(position: .leading, values: [0, 4, 8]) { a in AxisValueLabel { if let d = a.as(Double.self) { Text("\(Int(d)) h") } } } }
                .chartXAxis { AxisMarks(values: .stride(by: .day, count: 3)) { a in AxisValueLabel(centered: true) { if let d = a.as(Date.self) { Text(Day(d).shortName) } } } }
                .frame(height: 150)
            }
        }
    }

    @ViewBuilder private var pulse: some View {
        let v = values(35, \.restingHR)
        if v.count >= 3 {
            let range = HealthBaseline.restingRange(store.data, before: shown)
            let lo = min(v.map(\.value).min()!, range?.low ?? 200) - 2, hi = max(v.map(\.value).max()!, range?.high ?? 0) + 2
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .firstTextBaseline) {
                    Section_(title: "Ruhepuls")
                    Text(Num.de(v.last!.value, 0)).font(.tall(34))
                }
                Chart {
                    if let r = range {
                        RectangleMark(xStart: .value("Von", v.first!.day.date), xEnd: .value("Bis", v.last!.day.date), yStart: .value("Unten", r.low), yEnd: .value("Oben", r.high))
                            .foregroundStyle(Color.white.opacity(0.10))
                    }
                    ForEach(v) { n in
                        LineMark(x: .value("Tag", n.day.date), y: .value("Puls", n.value))
                            .foregroundStyle(.white).lineStyle(StrokeStyle(lineWidth: 2.2, lineCap: .round, lineJoin: .round)).interpolationMethod(.monotone)
                    }
                    if let l = v.last { PointMark(x: .value("Tag", l.day.date), y: .value("Puls", l.value)).foregroundStyle(.white).symbolSize(52) }
                }
                .chartYScale(domain: lo...hi)
                .chartYAxis { AxisMarks(position: .leading, values: .automatic(desiredCount: 3)) { _ in AxisValueLabel() } }
                .chartXAxis { AxisMarks(values: .stride(by: .day, count: 10)) { a in AxisValueLabel { if let d = a.as(Date.self) { Text(Day(d).short) } } } }
                .frame(height: 150)
                if range != nil { Text("Die helle Fläche ist dein normaler Bereich.").font(.footnote).foregroundStyle(Ink.soft) }
            }
        }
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
        }
    }

    private func line(_ name: String, _ days: [Day], rest: @escaping (Day) -> Bool = { _ in false }, _ done: @escaping (Day) -> Bool) -> some View {
        let hit = days.filter(done).map(\.longName).joined(separator: ", ")
        return HStack(spacing: 0) {
            Text(name).font(.subheadline).frame(width: 78, alignment: .leading)
            ForEach(days, id: \.index) { d in dot(done(d), rest(d), d).frame(maxWidth: .infinity) }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(hit.isEmpty ? "\(name): noch nicht" : "\(name): \(hit)")
    }

    @ViewBuilder private func dot(_ on: Bool, _ rest: Bool, _ d: Day) -> some View {
        ZStack {
            if on {
                Circle().fill(.white)
                Image(systemName: "checkmark").font(.system(size: 11, weight: .bold)).foregroundStyle(.black)
            } else if rest {
                Capsule().fill(Ink.faint).frame(width: 9, height: 2)
            } else {
                Circle().fill(Color.white.opacity(d < store.today ? 0.2 : 0.09))
            }
        }
        .frame(width: 26, height: 26)
    }
}
