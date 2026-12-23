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
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    HStack {
                        Text("Woche \(monday.isoWeek), \(monday.short) bis \((monday + 6).short)").foregroundStyle(Ink.soft)
                        Spacer()
                        arrow("chevron.left", "Woche davor", monday > earliest) { back += 1 }
                        arrow("chevron.right", "Woche danach", back > 0) { back -= 1 }
                    }
                    Text(r.lead).font(.title2.weight(.semibold)).padding(.top, 8).fixedSize(horizontal: false, vertical: true)

                    if back == 0 { early.padding(.top, 26) }
                    sleep.padding(.top, 34)
                    pulse.padding(.top, 34)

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
            .background(.black)
            .navigationTitle("Report")
        }
    }

    private func arrow(_ icon: String, _ name: String, _ on: Bool, _ run: @escaping () -> Void) -> some View {
        Button(action: run) { Image(systemName: icon).font(.system(size: 16, weight: .semibold)).frame(width: 40, height: 44).contentShape(.rect) }
            .buttonStyle(RowButton()).disabled(!on).opacity(on ? 1 : 0.3).accessibilityLabel(name)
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
        .background(loud ? Color.white : Ink.fill, in: .rect(cornerRadius: 22))
    }

    // MARK: Verlauf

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
                        .foregroundStyle(n.day >= monday ? Color.white : Color.white.opacity(0.36)).clipShape(.capsule)
                    RuleMark(y: .value("Ziel", 8)).foregroundStyle(Color.white.opacity(0.4)).lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 4]))
                }
                .chartYScale(domain: 0...10.5)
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
                            .foregroundStyle(.white).lineStyle(StrokeStyle(lineWidth: 2.2, lineCap: .round, lineJoin: .round))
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
