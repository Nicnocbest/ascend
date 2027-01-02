import SwiftUI

extension Ruler {
    /// Drei gleich breite Felder: Locker, Normal, Voll
    static func place(_ score: Int) -> Double {
        let s = Double(score)
        let low = Double(Readiness.easy), high = Double(Readiness.strong)
        if s < low { return s / low / 3 }
        if s < high { return (1 + (s - low) / (high - low)) / 3 }
        return min(1, (2 + (s - high) / (100 - high)) / 3)
    }
}

/// Der Zeiger läuft beim ersten Anzeigen hoch bis zu deinem Wert
struct ScoreRuler: View {
    var score: Int
    @State private var lit = 0.0
    @Environment(\.accessibilityReduceMotion) private var calm

    var body: some View {
        Ruler(value: Ruler.place(score) * lit, color: score >= Readiness.strong ? Ink.gain : .white)
            .allowsHitTesting(false)
            .onAppear {
                if calm { lit = 1 } else { withAnimation(.easeOut(duration: 1.1).delay(0.3)) { lit = 1 } }
            }
            .animation(.snappy(duration: 0.5), value: score)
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

    /// Dein üblicher Schlaf auf dem Maßband, sonst acht Stunden
    static func usual(_ data: AppData, _ today: Day) -> Double {
        let h = data.health[today.iso]?.sleep ?? HealthBaseline.sleepRange(data, before: today)?.mid ?? 8
        return min(11, max(4, (h * 4).rounded() / 4))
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
    @Environment(\.dynamicTypeSize) private var type
    @State private var hours = 8.0
    @State private var details = false

    var body: some View {
        let f = store.form
        VStack(alignment: .leading, spacing: 0) {
            if Sick.now(store.data) != nil { resting } else if f.sick { warning } else if f.score == nil && !f.chosen { if early { bed } else { ask } } else { known(f) }
        }
        .sheet(isPresented: $details) { FormSheet().presentationDetents([.fraction(0.8), .large]) }
        .onAppear {
            hours = SleepRuler.usual(store.data, store.today)
            if Demo.value("-open") == "form" { details = true }
        }
    }

    /// Bei sehr großer Schrift steht die Zahl über dem Text statt daneben
    private var line: AnyLayout {
        type.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4)) : AnyLayout(HStackLayout(spacing: 16))
    }

    // MARK: Krank

    /// Ersetzt die Tagesform ganz, damit nur eine Sache dasteht. Alles Weitere steht auf der Seite dahinter.
    private var warning: some View {
        let r = HealthBaseline.reading(store.data, today: store.today)
        return VStack(alignment: .leading, spacing: 0) {
            Button { Way.shared.open = .warn } label: {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(r.title).font(.title3.weight(.semibold)).multilineTextAlignment(.leading)
                        Spacer(minLength: 8)
                        Image(systemName: "chevron.right").font(.system(size: 14, weight: .semibold)).opacity(0.4)
                    }
                    Text(r.detail).font(.subheadline).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                }
            }
            .buttonStyle(RowButton())
            // Passen beide Knöpfe nicht nebeneinander, stehen sie untereinander
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) { choices }
                VStack(spacing: 8) { choices }
            }
            .padding(.top, 16)
        }
        .foregroundStyle(.black)
        .padding(20)
        .background(.white, in: .rect(cornerRadius: 26))
    }

    @ViewBuilder private var choices: some View {
        choice("Ich bin krank", dark: true) { withAnimation(.snappy) { store.sick(from: store.today) } }
        if store.plan.focus != nil, !store.plan.done { choice("Trotzdem locker trainieren", dark: false, anyway) }
    }

    private func choice(_ text: String, dark: Bool, _ run: @escaping () -> Void) -> some View {
        Button(action: run) {
            Text(text).font(.subheadline.weight(.semibold)).foregroundStyle(dark ? .white : .black).lineLimit(1).fixedSize()
                .padding(.horizontal, 12).frame(maxWidth: .infinity, minHeight: 46)
                .background(Color.black.opacity(dark ? 1 : 0.08), in: .capsule)
        }
        .buttonStyle(RowButton())
    }

    /// Krank gemeldet: nur ausruhen, und ein Knopf für später
    private var resting: some View {
        let r = HealthBaseline.reading(store.data, today: store.today)
        return VStack(alignment: .leading, spacing: 0) {
            Button { Way.shared.open = .warn } label: {
                HStack(spacing: 16) {
                    Image(systemName: "bed.double.fill").font(.system(size: 22, weight: .semibold)).frame(width: 56, height: 56).background(Ink.fill, in: .circle).accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(r.title).font(.headline)
                        Text(r.detail).font(.subheadline).foregroundStyle(Ink.soft)
                    }
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    Image(systemName: "chevron.right").font(.system(size: 14, weight: .semibold)).foregroundStyle(Ink.faint)
                }
                .contentShape(.rect)
            }
            .buttonStyle(RowButton())
            Button("Ich bin wieder fit") { withAnimation(.snappy) { store.fit() } }.buttonStyle(SolidButton(quiet: true)).padding(.top, 18)
        }
    }

    /// Locker ist schon der Vorschlag. Damit es als deine Entscheidung zählt, wird es direkt eingetragen.
    private func anyway() {
        let key = store.today.iso
        withAnimation(.snappy) {
            store.update { d in
                var m = d.formFor ?? [:]
                m[key] = .easy
                d.formFor = m
            }
        }
    }

    // MARK: Noch nichts von der Nacht bekannt

    /// Nach Mitternacht hast du noch gar nicht geschlafen, also wird auch nicht danach gefragt
    private var early: Bool { Calendar.current.component(.hour, from: Demo.now) < 4 }

    private var bed: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("Ab ins Bett").font(.headline)
            Text("Morgen früh richtet sich dein Training nach dieser Nacht.").font(.subheadline).foregroundStyle(Ink.soft).fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private var ask: some View {
        VStack(alignment: .leading, spacing: 0) {
            line {
                Text(Num.hours(hours)).font(.tall(60)).lineLimit(1).fixedSize().contentTransition(.numericText()).animation(.snappy(duration: 0.2), value: hours)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Stunden geschlafen?").font(.headline)
                    Text("Danach richtet sich dein Training.").font(.subheadline).foregroundStyle(Ink.soft)
                }
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            SleepRuler(hours: $hours).padding(.top, 2)
            Button("Übernehmen") { withAnimation(.snappy) { store.mergeHealth([store.today: HealthDay(sleep: hours)]) } }
                .buttonStyle(SolidButton(quiet: true)).padding(.top, 10)
            if health.status == .connected {
                Text("Oder öffne kurz Google Health, dann kommt deine Nacht von allein.")
                    .font(.footnote).foregroundStyle(Ink.soft).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, minHeight: 44)
            } else {
                Button(action: connect) {
                    Text("Oder automatisch mit deiner Fitbit").font(.subheadline).foregroundStyle(Ink.soft).frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(RowButton())
            }
        }
    }

    // MARK: Tagesform

    private func known(_ f: DayForm) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Button { details = true } label: {
                line {
                    if let s = f.score { Text("\(s)").font(.tall(60)).lineLimit(1).fixedSize().contentTransition(.numericText()) }
                    VStack(alignment: .leading, spacing: 2) {
                        Text(title(f)).font(.headline)
                        Text(detail(f)).font(.subheadline).foregroundStyle(Ink.soft)
                    }
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    if !type.isAccessibilitySize {
                        Image(systemName: "chevron.right").font(.system(size: 14, weight: .semibold)).foregroundStyle(Ink.faint)
                    }
                }
                .contentShape(.rect)
            }
            .buttonStyle(RowButton())
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Tagesform\(f.score.map { " \($0) von 100" } ?? ""). \(title(f)). \(detail(f))")
            .accessibilityAddTraits(.isButton)
            .accessibilityIdentifier("Tagesform")
            if let s = f.score { ScoreRuler(score: s).padding(.top, 2) }
            if store.plan.focus != nil, !store.plan.done { FormPicker().padding(.top, 10) }
        }
    }

    private func title(_ f: DayForm) -> String {
        let p = store.plan
        if p.focus != nil, !p.done { return f.score == nil && f.form == .normal ? "Alles wie geplant" : f.title }
        // Ohne Training zählt nur, wie gut du dich erholst
        switch f.form {
        case .strong: return "Gut erholt"
        case .normal: return "Alles im Lot"
        case .easy: return "Ruh dich heute aus"
        }
    }

    /// "7:16 h Schlaf, Puls wie sonst"
    private func detail(_ f: DayForm) -> String {
        if f.chosen { return f.score == nil || f.form == f.advice ? "Selbst gewählt" : "Selbst gewählt. Deine Werte sagen: \(f.advice.label)." }
        if f.back { return "Du warst krank. Die ersten Tage bleibt es leicht." }
        let night = f.parts.first(where: { $0.id == "Schlaf" })
        let pulse = f.parts.first(where: { $0.id == "Ruhepuls" })
        var out: [String] = []
        if let n = night { out.append("\(n.value) Schlaf") }
        if let p = pulse { out.append("Puls " + p.note.replacingOccurrences(of: " als sonst", with: "")) } else if let n = night { out.append(n.note) }
        return out.joined(separator: ", ")
    }
}

/// Was die Tagesform gegenüber dem normalen Plan ändert
enum FormEffect {
    @MainActor
    static func text(_ store: AppStore, _ list: [Exercise]) -> String {
        if store.phase.light { return "Diese Woche ist die leichte Woche. Da bleibt es überall ein Satz weniger." }
        let now = store.doses(list)
        if now.contains(where: \.light) { return "Überall ein Satz weniger und etwas leichter. Das zählt nicht als Rückschritt." }
        let plan = Dosing.doses(store.data, list, form: .normal, phase: store.phase, rows: store.rows)
        let more = now.map(\.sets).reduce(0, +) - plan.map(\.sets).reduce(0, +)
        let open = now.contains(where: \.open)
        let last = "Bei manchen Übungen im letzten Satz so viele, wie sauber gehen."
        if more <= 0 { return open ? last : "Genau nach Plan." }
        let first = more == 1 ? "Ein Satz mehr als geplant." : "\(Num.words(more)) Sätze mehr als geplant."
        return open ? first + " " + last : first
    }
}

/// Woher die Tagesform kommt und was sie heute ändert
struct FormSheet: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var editing = false
    @State private var warn = false
    @State private var hours = 8.0

    var body: some View {
        let f = store.form
        let r = HealthBaseline.reading(store.data, today: store.today)
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .firstTextBaseline) {
                    Text("Tagesform").font(.title2.weight(.semibold))
                    Spacer()
                    if let s = f.score { Text("\(s)").font(.tall(52)).contentTransition(.numericText()) }
                }
                .padding(.top, 22)
                if let s = f.score { ScoreRuler(score: s) }
                today.padding(.top, 12)
                if current, r.level == .alert || r.level == .watch { note(r).padding(.top, 20) }
                VStack(spacing: 0) {
                    ForEach(f.parts) { p in
                        if p.id == "Schlaf" {
                            Button { withAnimation(.snappy) { editing.toggle() } } label: { row(p) }
                                .buttonStyle(RowButton()).accessibilityHint("Stunden ändern")
                            if editing { edit }
                        } else {
                            row(p)
                        }
                        Hairline()
                    }
                    if !f.parts.contains(where: { $0.id == "Schlaf" }) { edit }
                }
                .padding(.top, 14)
                Text(foot(r)).font(.footnote).foregroundStyle(Ink.soft).fixedSize(horizontal: false, vertical: true).padding(.top, 16)
                Button("Fertig") { dismiss() }.buttonStyle(SolidButton()).padding(.top, 22)
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 20)
        }
        .scrollIndicators(.hidden)
        .scrollBounceBehavior(.basedOnSize)
        .environment(\.onGlass, true)
        .sheet(isPresented: $warn) { WarnView() }
        .onAppear { hours = SleepRuler.usual(store.data, store.today) }
    }

    /// Gibt es schon einen Puls von heute? Sonst wären die Werte im Hinweis von gestern.
    private var current: Bool { store.data.health[store.today.iso]?.restingHR != nil }

    @ViewBuilder private var today: some View {
        let p = store.plan
        if p.done {
            Text("Dein Training für heute ist geschafft.").foregroundStyle(Ink.soft)
        } else if let focus = p.focus {
            VStack(alignment: .leading, spacing: 12) {
                FormPicker()
                Text(FormEffect.text(store, Planner.exercises(store.data, focus, p.place)))
                    .foregroundStyle(Ink.soft).fixedSize(horizontal: false, vertical: true)
            }
        } else {
            Text("Heute ist kein Training geplant. Je besser du schläfst, desto mehr kannst du beim nächsten Mal machen.")
                .foregroundStyle(Ink.soft).fixedSize(horizontal: false, vertical: true)
        }
    }

    /// Hinweis der Frühwarnung. Alles dazu steht auf ihrer eigenen Seite.
    private func note(_ r: HealthBaseline.Reading) -> some View {
        Button { warn = true } label: {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(r.title).font(.body.weight(.semibold))
                    Text(r.facts).font(.subheadline).foregroundStyle(Ink.soft)
                }
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.right").font(.system(size: 14, weight: .semibold)).foregroundStyle(Ink.faint)
            }
            .padding(16)
            .background(Ink.fill, in: .rect(cornerRadius: 22))
        }
        .buttonStyle(RowButton())
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }

    private func row(_ p: DayForm.Part) -> some View {
        VStack(spacing: 9) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 1) {
                    HStack(alignment: .firstTextBaseline, spacing: 7) {
                        Text(p.id).font(.body.weight(.semibold))
                        if p.id == "Schlaf" { Image(systemName: "pencil").font(.footnote.weight(.semibold)).foregroundStyle(Ink.faint).accessibilityHidden(true) }
                    }
                    Text(p.note).font(.subheadline).foregroundStyle(Ink.soft)
                }
                Spacer()
                Text(p.value).font(p.id == "Belastung" ? .body.weight(.semibold) : .tall(34)).contentTransition(.numericText())
            }
            GeometryReader { g in
                Capsule().fill(Color.white.opacity(0.16))
                Capsule().fill(.white).frame(width: max(4, g.size.width * p.share))
            }
            .frame(height: 4)
            .accessibilityHidden(true)
        }
        .padding(.vertical, 13)
        .contentShape(.rect)
    }

    private var edit: some View {
        VStack(spacing: 10) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text(Num.hours(hours)).font(.tall(44)).contentTransition(.numericText()).animation(.snappy(duration: 0.2), value: hours)
                Text("Stunden geschlafen").foregroundStyle(Ink.soft)
                Spacer(minLength: 0)
            }
            SleepRuler(hours: $hours)
            Button("Übernehmen") {
                withAnimation(.snappy) {
                    store.mergeHealth([store.today: HealthDay(sleep: hours)])
                    editing = false
                }
            }
            .buttonStyle(SolidButton(quiet: true))
        }
        .padding(.vertical, 12)
    }

    private func foot(_ r: HealthBaseline.Reading) -> String {
        if store.form.back { return "Du warst krank. Deshalb fängt es ein paar Tage locker an, egal wie gut deine Werte sind." }
        let learning = r.level == .learning && r.nights > 0 && r.missing > 0
        let more = learning ? " In \(r.missing == 1 ? "einer Nacht" : "\(r.missing) Nächten") zählt auch dein Ruhepuls mit." : ""
        let steady = store.form.steady ? "Du hast wenig geschlafen, aber zuletzt schon locker trainiert. Deshalb geht es heute nach Plan weiter. " : ""
        return steady + "Rechnet mit deinen letzten Nächten und den letzten zwei Tagen." + more
    }
}
