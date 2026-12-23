import SwiftUI

extension Ruler {
    /// Drei gleich breite Felder: Locker, Normal, Voll
    static func place(_ score: Int) -> Double {
        let s = Double(score)
        if s < 58 { return s / 58 / 3 }
        if s < 84 { return (1 + (s - 58) / 26) / 3 }
        return min(1, (2 + (s - 84) / 16) / 3)
    }
}

/// Schlaf auf dem Maßband einstellen, in Viertelstunden
struct SleepRuler: View {
    @Binding var hours: Double
    private let low = 4.0, high = 11.0

    var body: some View {
        GeometryReader { g in
            Ruler(value: (hours - low) / (high - low), ticks: 56, every: 8)
                .contentShape(.rect)
                .gesture(DragGesture(minimumDistance: 3).onChanged { v in set(v.location.x / max(1, g.size.width)) })
                .onTapGesture { p in set(p.x / max(1, g.size.width)) }
        }
        .frame(height: 40)
        .sensoryFeedback(.selection, trigger: hours)
        .accessibilityElement()
        .accessibilityLabel("Schlaf")
        .accessibilityValue("\(Num.hours(hours)) Stunden")
        .accessibilityAdjustableAction { d in hours = min(high, max(low, hours + (d == .increment ? 0.25 : -0.25))) }
    }

    private func set(_ t: CGFloat) {
        let raw = low + (high - low) * Double(min(1, max(0, t)))
        let h = (raw * 4).rounded() / 4
        if h != hours { hours = h }
    }
}

struct FormPicker: View {
    @Environment(AppStore.self) private var store
    var body: some View {
        Segments(options: Form.allCases, selected: store.form.form, name: { $0.label }) { store.choose($0) }
    }
}

/// Wie fit du heute bist. Daraus wird, wie hart das Training ist.
struct FormCard: View {
    var connect: () -> Void
    @Environment(AppStore.self) private var store
    @Environment(HealthService.self) private var health
    @State private var hours = 8.0
    @State private var details = false
    @State private var lit = 0.0

    var body: some View {
        let f = store.form
        VStack(alignment: .leading, spacing: 0) {
            if f.score == nil && !f.chosen { ask } else { known(f) }
        }
        .sheet(isPresented: $details) { FormSheet().presentationDetents([.fraction(0.8), .large]) }
        .onAppear {
            if Demo.value("-open") == "form" { details = true }
            withAnimation(.easeOut(duration: 1.1).delay(0.35)) { lit = 1 }
        }
    }

    /// Noch nichts von der Nacht bekannt
    private var ask: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 16) {
                Text(Num.hours(hours)).font(.tall(60)).lineLimit(1).contentTransition(.numericText()).animation(.snappy(duration: 0.2), value: hours)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Stunden geschlafen?").font(.headline).lineLimit(1).minimumScaleFactor(0.8)
                    Text("Danach richtet sich dein Training.").font(.subheadline).foregroundStyle(Ink.soft).fixedSize(horizontal: false, vertical: true)
                }
            }
            SleepRuler(hours: $hours).padding(.top, 2)
            Button("Übernehmen") { withAnimation(.snappy) { store.mergeHealth([store.today: HealthDay(sleep: hours)]) } }
                .buttonStyle(SolidButton(quiet: true)).padding(.top, 10)
            if health.status != .connected {
                Button("Oder automatisch mit deiner Fitbit", action: connect)
                    .font(.subheadline).foregroundStyle(Ink.soft).frame(maxWidth: .infinity, minHeight: 44).buttonStyle(RowButton())
            }
        }
    }

    private func known(_ f: DayForm) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Button { details = true } label: {
                HStack(spacing: 16) {
                    if let s = f.score { Text("\(s)").font(.tall(60)).lineLimit(1).contentTransition(.numericText()) }
                    VStack(alignment: .leading, spacing: 2) {
                        Text(title(f)).font(.headline).lineLimit(1).minimumScaleFactor(0.85)
                        Text(detail(f)).font(.subheadline).foregroundStyle(Ink.soft).lineLimit(2).multilineTextAlignment(.leading)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right").font(.system(size: 14, weight: .semibold)).foregroundStyle(Ink.faint)
                }
                .contentShape(.rect)
            }
            .buttonStyle(RowButton())
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Tagesform\(f.score.map { " \($0) von 100" } ?? ""). \(title(f)). \(detail(f))")
            .accessibilityAddTraits(.isButton)
            .accessibilityIdentifier("Tagesform")
            if let s = f.score { Ruler(value: Ruler.place(s) * lit, color: s >= 84 ? Ink.gain : .white).padding(.top, 2) }
            if store.plan.focus != nil, !store.plan.done { FormPicker().padding(.top, 10) }
        }
    }

    private func title(_ f: DayForm) -> String {
        if store.plan.focus != nil || f.sick { return f.title }
        // Ohne Training zählt nur, wie gut du dich erholst
        switch f.form {
        case .strong: return "Gut erholt"
        case .normal: return "Alles im Lot"
        case .easy: return "Ruh dich heute aus"
        }
    }

    private func detail(_ f: DayForm) -> String {
        if f.chosen { return f.score == nil ? "Selbst gewählt" : "Selbst gewählt. Deine Werte sagen: \(f.advice.label)." }
        return f.reason
    }
}

/// Woher die Tagesform kommt und was sie heute ändert
struct FormSheet: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var editing = false
    @State private var hours = 8.0

    var body: some View {
        let f = store.form
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .firstTextBaseline) {
                    Text("Tagesform").font(.title2.weight(.semibold))
                    Spacer()
                    if let s = f.score { Text("\(s)").font(.tall(52)) }
                }
                .padding(.top, 22)
                if let s = f.score { Ruler(value: Ruler.place(s), color: s >= 84 ? Ink.gain : .white) }
                today(f).padding(.top, 12)
                VStack(spacing: 0) {
                    ForEach(f.parts) { p in
                        row(p)
                        if p.id == "Schlaf", editing { edit }
                        Hairline()
                    }
                    if !f.parts.contains(where: { $0.id == "Schlaf" }) { edit }
                }
                .padding(.top, 22)
                Text(foot).font(.footnote).foregroundStyle(Ink.soft).fixedSize(horizontal: false, vertical: true).padding(.top, 16)
                Button("Fertig") { dismiss() }.buttonStyle(SolidButton()).padding(.top, 22)
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 20)
        }
        .scrollIndicators(.hidden)
        .onAppear { hours = store.data.health[store.today.iso]?.sleep ?? 8 }
    }

    @ViewBuilder private func today(_ f: DayForm) -> some View {
        let p = store.plan
        if p.done {
            Text("Dein Training für heute ist geschafft.").foregroundStyle(Ink.soft)
        } else if let focus = p.focus {
            let list = Planner.exercises(store.data, focus, p.place)
            VStack(alignment: .leading, spacing: 12) {
                FormPicker()
                Text(store.phase.light ? "Diese Woche ist die leichte Woche. Deshalb bleibt es überall ein Satz weniger." : Dosing.summary(store.doses(list), list))
                    .foregroundStyle(Ink.soft).fixedSize(horizontal: false, vertical: true)
            }
        } else {
            Text("Heute ist kein Training geplant. Je besser du schläfst, desto mehr kannst du beim nächsten Mal machen.")
                .foregroundStyle(Ink.soft).fixedSize(horizontal: false, vertical: true)
        }
    }

    private func row(_ p: DayForm.Part) -> some View {
        Button { if p.id == "Schlaf" { withAnimation(.snappy) { editing.toggle() } } } label: {
            VStack(spacing: 9) {
                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(p.id).font(.body.weight(.semibold))
                        Text(p.note).font(.subheadline).foregroundStyle(Ink.soft)
                    }
                    Spacer()
                    Text(p.value).font(p.id == "Belastung" ? .body.weight(.semibold) : .tall(34))
                }
                GeometryReader { g in
                    Capsule().fill(Color.white.opacity(0.16))
                    Capsule().fill(.white).frame(width: max(4, g.size.width * p.share))
                }
                .frame(height: 4)
            }
            .padding(.vertical, 13)
        }
        .buttonStyle(RowButton())
        .disabled(p.id != "Schlaf")
        .accessibilityElement(children: .combine)
        .accessibilityHint(p.id == "Schlaf" ? "Stunden ändern" : "")
    }

    private var edit: some View {
        VStack(spacing: 10) {
            HStack { Text(Num.hours(hours)).font(.tall(44)).contentTransition(.numericText()).animation(.snappy(duration: 0.2), value: hours); Text("Stunden geschlafen").foregroundStyle(Ink.soft); Spacer() }
            SleepRuler(hours: $hours)
            Button("Übernehmen") { withAnimation(.snappy) { store.mergeHealth([store.today: HealthDay(sleep: hours)]); editing = false } }.buttonStyle(SolidButton(quiet: true))
        }
        .padding(.vertical, 12)
    }

    private var foot: String {
        let r = HealthBaseline.reading(store.data, today: store.today)
        let learning = r.level == .learning && r.missing > 0 && !store.data.health.isEmpty
        let more = learning ? " Noch \(r.missing) \(r.missing == 1 ? "Nacht" : "Nächte") mit Ruhepuls, dann kennt die App deine Normalwerte und wird genauer." : ""
        return "Rechnet mit deiner Nacht und den letzten zwei Tagen. Lockere Trainings zählen nicht als Rückschritt." + more
    }
}
