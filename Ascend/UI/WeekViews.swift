import SwiftUI

/// Sieben Tage zum Antippen
struct DayToggles: View {
    var title: String
    var days: [Day]
    var on: (Day) -> Bool
    var over: (Day) -> Bool = { _ in false }
    var tap: (Day) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(.body.weight(.semibold))
            HStack(spacing: 6) {
                ForEach(days, id: \.index) { d in
                    let active = on(d)
                    Button { tap(d) } label: {
                        Text(d.shortName).font(.subheadline.weight(.semibold)).foregroundStyle(active ? .black : .white)
                            .frame(maxWidth: .infinity, minHeight: 46).background(active ? Color.white : Ink.fill, in: .rect(cornerRadius: 14))
                    }
                    .buttonStyle(RowButton())
                    .disabled(over(d)).opacity(over(d) ? 0.35 : 1)
                    .accessibilityLabel(d.longName).accessibilityAddTraits(active ? .isSelected : [])
                }
            }
        }
    }
}

/// Fußball, Training und Papa-Tage. Steht in der Einführung und in den Einstellungen.
struct WeekEditor: View {
    @Environment(AppStore.self) private var store

    var body: some View {
        let week = (0..<7).map { store.today.weekStart + $0 }
        VStack(alignment: .leading, spacing: 26) {
            DayToggles(title: "Wann ist Fußball?", days: week, on: { store.data.week[$0.weekday].plays }) { d in
                set(d) { .of(trains: $0.trains, plays: !$0.plays) }
            }
            VStack(alignment: .leading, spacing: 8) {
                DayToggles(title: "Wann willst du trainieren?", days: week, on: { store.data.week[$0.weekday].trains }) { d in
                    set(d) { .of(trains: !$0.trains, plays: $0.plays) }
                }
                Text(hint).font(.footnote).foregroundStyle(Ink.soft).fixedSize(horizontal: false, vertical: true)
            }
            DayToggles(title: "Wann bist du als Nächstes bei Papa?", days: (0..<7).map { store.today + $0 }, on: { store.data.place(on: $0) == .dad }) { store.toggleDad($0) }
            VStack(alignment: .leading, spacing: 10) {
                Text("So sehen die nächsten Tage aus").font(.body.weight(.semibold))
                HStack(alignment: .top, spacing: 0) {
                    ForEach(Planner.days(store.data, from: store.today, count: 7, today: store.today)) { d in
                        VStack(spacing: 4) {
                            Text(d.day.shortName).font(.footnote).foregroundStyle(Ink.soft)
                            Text(d.focus?.short ?? d.kind.label).font(.caption.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.7).foregroundStyle(d.focus == nil ? Ink.soft : .white)
                            DayMarks(plan: d)
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
            }
        }
    }

    private var hint: String {
        let n = store.data.week.filter(\.trains).count
        if n > 5 { return "\(n) Tage sind viel. Lass besser einen frei, denn Muskeln wachsen in der Pause." }
        if n < 3 { return "Für Muskeln sind drei Tage oder mehr besser." }
        if store.data.week.contains(.both) { return "Fußball und Training am selben Tag geht. Lass dazwischen am besten ein paar Stunden." }
        return "Drei bis fünf Tage sind ideal."
    }

    private func set(_ d: Day, _ change: (DayKind) -> DayKind) {
        store.update { $0.week[d.weekday] = change($0.week[d.weekday]) }
    }
}

/// Kleine Zeichen unter einem Tag: Fußball am Trainingstag und bei Papa
struct DayMarks: View {
    var plan: DayPlan
    var body: some View {
        HStack(spacing: 3) {
            if plan.kind == .both { Image(systemName: "soccerball") }
            if plan.place == .dad { Image(systemName: "house.fill") }
        }
        .font(.system(size: 9)).foregroundStyle(Ink.soft).frame(height: 11)
    }
}

/// Jede Woche anders: an welchen Tagen du bei Papa bist
struct DadSheet: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let monday = store.today.weekStart
        VStack(alignment: .leading, spacing: 24) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Wann bist du bei Papa?").font(.title2.weight(.semibold))
                Text("Dann bekommst du Übungen, die dort gehen.").foregroundStyle(Ink.soft)
            }
            .padding(.top, 30)
            row("Diese Woche", monday)
            row("Nächste Woche", monday + 7)
            Spacer(minLength: 0)
            Button("Fertig") { store.update { $0.dadWeek = monday }; dismiss() }.buttonStyle(SolidButton()).padding(.bottom, 12)
        }
        .padding(.horizontal, 24)
    }

    private func row(_ title: String, _ first: Day) -> some View {
        DayToggles(title: title, days: (0..<7).map { first + $0 }, on: { store.data.place(on: $0) == .dad }, over: { $0 < store.today }) { store.toggleDad($0) }
    }
}
