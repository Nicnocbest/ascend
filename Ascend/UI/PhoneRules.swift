import SwiftUI

/// Die Regeln. Strenger gilt sofort, lockerer erst nach einem Tag.
struct PhoneRulesView: View {
    @Environment(AppStore.self) private var store

    private var phone: Phone? { store.data.phone }

    var body: some View {
        ScrollView {
            if let p = phone {
                VStack(alignment: .leading, spacing: 0) {
                    Text(p.fresh(Demo.now) ? "Gerade erst eingerichtet, noch kannst du alles sofort ändern." : "Strenger gilt sofort. Lockerer erst nach 24 Stunden.")
                        .foregroundStyle(Ink.soft).fixedSize(horizontal: false, vertical: true).padding(.top, 6).padding(.bottom, 20)
                    Hairline()
                    way(.apps, "Apps", Phone.names(p.wish.apps))
                    Hairline()
                    PhoneDials(rules: p.wish) { r in store.update { $0.phone?.set(r, now: Demo.now) } }.padding(.top, 24)
                    if let c = p.change, c.rules != nil {
                        Label("Gilt ab \(Phone.when(c.from, now: Demo.now))", systemImage: "clock").font(.subheadline.weight(.semibold)).foregroundStyle(Ink.gain).padding(.top, 18)
                    }
                    Hairline().padding(.top, 30)
                    way(.lock, "Sperre in Kurzbefehle", p.asked == nil ? "Fehlt noch" : p.broken == true ? "Meldet sich nicht" : "Klappt")
                    Hairline()
                    way(.wall, "Kurzbefehle zusperren", p.bolted == true ? "Eingerichtet" : "Damit du die Sperre nicht einfach löschst")
                    Hairline()
                    way(.exit, "Ausschalten", p.change != nil && p.change?.rules == nil ? "Angemeldet" : "Dauert einen Tag")
                    Hairline()
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 36)
                .animation(.snappy, value: p)
            }
        }
        .scrollIndicators(.hidden)
        .modifier(DemoScroll())
        .background(.black)
        .navigationTitle("Regeln")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func way(_ to: PhonePage, _ name: String, _ note: String) -> some View {
        NavigationLink(value: to) {
            HStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(name).font(.body.weight(.semibold))
                    Text(note).font(.subheadline).foregroundStyle(Ink.soft).lineLimit(2)
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 8)
                Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(Ink.faint)
            }
            .frame(minHeight: 72)
        }
        .buttonStyle(RowButton())
    }
}

/// Minuten am Tag, nach dem Training und was vorher kommt
struct PhoneDials: View {
    var rules: Phone.Rules
    var set: (Phone.Rules) -> Void

    private enum Before: Hashable { case nothing, push, math }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            title("Jeden Tag", "Minuten auf dem Konto")
            Segments(options: options([30, 60, 90, 120], rules.daily), selected: rules.daily, name: { "\($0)" }) { v in change { $0.daily = v } }
            title("Nach dem Training", "So viele kommen dazu").padding(.top, 26)
            Segments(options: options([0, 30, 60, 90], rules.bonus), selected: rules.bonus, name: { $0 == 0 ? "Keine" : "\($0)" }) { v in change { $0.bonus = v } }
            title("Vor dem Zahlen", "Was du jedes Mal dafür machst").padding(.top, 26)
            Segments(options: [Before.nothing, .push, .math], selected: rules.toll == nil ? Before.nothing : rules.toll == .push ? .push : .math, name: { $0 == .nothing ? "Nichts" : $0 == .push ? "Liegestütze" : "Rechnen" }) { b in
                change {
                    $0.toll = b == .nothing ? nil : b == .push ? .push : .math
                    if let t = $0.toll, !t.counts.contains($0.count) { $0.count = t.counts[1] }
                }
            }
            if let t = rules.toll {
                Segments(options: t.counts, selected: rules.count, name: { "\($0)" }) { n in change { $0.count = n } }.padding(.top, 10).transition(.opacity)
            }
        }
        .animation(.snappy, value: rules)
    }

    private func options(_ a: [Int], _ now: Int) -> [Int] { a.contains(now) ? a : (a + [now]).sorted() }

    private func change(_ f: (inout Phone.Rules) -> Void) {
        var r = rules
        f(&r)
        if r != rules { set(r) }
    }

    private func title(_ t: String, _ n: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(t).font(.body.weight(.semibold))
            Text(n).font(.subheadline).foregroundStyle(Ink.soft)
        }
        .padding(.bottom, 12)
        .accessibilityElement(children: .combine)
    }
}

/// Welche Apps gesperrt sind
struct PhoneAppsPage: View {
    @Environment(AppStore.self) private var store

    var body: some View {
        ScrollView {
            if let p = store.data.phone {
                VStack(alignment: .leading, spacing: 0) {
                    Text("Eine App dazu gilt sofort, eine weniger erst nach 24 Stunden. Nimm sie auch in Kurzbefehle dazu, dort sitzt die Sperre.")
                        .foregroundStyle(Ink.soft).fixedSize(horizontal: false, vertical: true).padding(.top, 6).padding(.bottom, 20)
                    PhoneApps(apps: p.wish.apps) { a in
                        guard !a.isEmpty else { return }
                        store.update { d in
                            guard var r = d.phone?.wish else { return }
                            r.apps = a
                            d.phone?.set(r, now: Demo.now)
                        }
                    }
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 36)
            }
        }
        .scrollIndicators(.hidden)
        .background(.black)
        .navigationTitle("Apps")
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// Liste zum Ankreuzen, und unten eine eigene
struct PhoneApps: View {
    var apps: [Phone.App]
    var set: ([Phone.App]) -> Void
    @State private var name = ""

    private var all: [Phone.App] { Phone.known + apps.filter { a in !Phone.known.contains { $0.name == a.name } } }

    var body: some View {
        VStack(spacing: 0) {
            Hairline()
            ForEach(all) { a in
                let on = apps.contains { $0.name == a.name }
                Button { set(on ? apps.filter { $0.name != a.name } : apps + [a]) } label: {
                    HStack {
                        Text(a.name).font(.body.weight(.semibold))
                        Spacer(minLength: 8)
                        Tick(done: on)
                    }
                    .frame(minHeight: 58)
                }
                .buttonStyle(RowButton())
                .accessibilityAddTraits(on ? .isSelected : [])
                Hairline()
            }
            HStack {
                TextField("Andere App", text: $name).font(.body.weight(.semibold)).submitLabel(.done).autocorrectionDisabled().onSubmit(add)
                if !name.trimmingCharacters(in: .whitespaces).isEmpty { Button("Dazu", action: add).font(.body.weight(.semibold)).buttonStyle(RowButton()) }
            }
            .frame(minHeight: 58)
            Hairline()
        }
        .sensoryFeedback(.selection, trigger: apps)
    }

    private func add() {
        let n = name.trimmingCharacters(in: .whitespaces)
        name = ""
        guard !n.isEmpty, !all.contains(where: { $0.name.lowercased() == n.lowercased() }) else { return }
        set(apps + [Phone.App(name: n)])
    }
}

// MARK: Sperre

/// Schritte mit Zahlen, weil die Reihenfolge zählt
private struct Steps: View {
    var list: [String]
    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            ForEach(Array(list.enumerated()), id: \.offset) { i, s in
                HStack(alignment: .firstTextBaseline, spacing: 14) {
                    Text("\(i + 1)").font(.tall(26)).foregroundStyle(Ink.gain).frame(width: 22, alignment: .leading)
                    Text(s).fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityElement(children: .combine)
            }
        }
    }
}

/// Die Automation in Kurzbefehle. Nur sie kann mit kostenloser Apple-ID eine fremde App aufhalten.
struct PhoneLockView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.openURL) private var openURL
    @State private var lost = false
    private let gate = PhoneGate.shared

    var body: some View {
        ScrollView {
            if let p = store.data.phone {
                let works = p.asked != nil && p.broken != true
                VStack(alignment: .leading, spacing: 0) {
                    Text(works ? "Klappt. iOS fragt Ascend jedes Mal, wenn eine dieser Apps aufgeht." : "Damit \(Phone.names(p.rules.apps)) nicht einfach aufgeht, muss iOS vorher Ascend fragen. Das stellst du einmal in Kurzbefehle ein.")
                        .foregroundStyle(Ink.soft).fixedSize(horizontal: false, vertical: true).padding(.top, 6).padding(.bottom, 26)
                    Steps(list: [
                        "Öffne Kurzbefehle, tippe auf „Automation“ und dann auf das Plus.",
                        "Wähle „App“ und kreuze an: \(p.rules.apps.map(\.name).joined(separator: ", ")).",
                        "Nimm „Wird geöffnet“ und „Sofort ausführen“, dann „Weiter“.",
                        "Suche nach „Handyzeit“, tippe auf „Handyzeit prüfen“ und auf „Fertig“.",
                    ])
                    Button("Kurzbefehle öffnen") { if let u = URL(string: "shortcuts://") { openURL(u) } }.buttonStyle(SolidButton(quiet: works)).padding(.top, 30)
                    if let a = p.rules.apps.first(where: { $0.link != nil }) {
                        Button("Mit \(a.name) ausprobieren") { Task { lost = !(await gate.probe(a)) } }.buttonStyle(SolidButton(quiet: true)).padding(.top, 10)
                        Text(lost ? "\(a.name) lässt sich von hier nicht öffnen. Geh selbst rein: Kommt Ascend dazwischen, klappt es." : "\(a.name) geht auf, und sofort bist du wieder hier. Dann sitzt die Sperre.")
                            .font(.footnote).foregroundStyle(Ink.soft).fixedSize(horizontal: false, vertical: true).padding(.top, 12)
                    }
                    if ProcessInfo.processInfo.operatingSystemVersion.majorVersion == 26, ProcessInfo.processInfo.operatingSystemVersion.minorVersion >= 6 {
                        Text("Dein iOS 26.\(ProcessInfo.processInfo.operatingSystemVersion.minorVersion) vergisst solche Automationen manchmal nach einem Neustart. Mit iOS 27 hältst du dir das eher vom Hals.")
                            .font(.footnote).foregroundStyle(Ink.soft).fixedSize(horizontal: false, vertical: true).padding(.top, 12)
                    }
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 36)
            }
        }
        .scrollIndicators(.hidden)
        .modifier(DemoScroll())
        .background(.black)
        .navigationTitle("Sperre")
        .navigationBarTitleDisplayMode(.inline)
        // Klingeln am Ende der Zeit braucht dieselbe Erlaubnis wie der Wecker
        .task { if !Demo.isOn { _ = await AlarmService.shared.allow(); _ = await Notifier.allow() } }
    }
}

/// Kurzbefehle lässt sich nicht selbst als Auslöser nehmen. Zusperren kann es nur die Bildschirmzeit von iOS.
struct PhoneWallView: View {
    @Environment(AppStore.self) private var store

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text("Wer die Automation löscht, ist frei. Dagegen hilft nur ein Code, den du nicht kennst. Lass ihn jemanden eintippen, dem du vertraust, zum Beispiel deine Eltern.")
                    .foregroundStyle(Ink.soft).fixedSize(horizontal: false, vertical: true).padding(.top, 6).padding(.bottom, 26)
                Steps(list: [
                    "Einstellungen, „Bildschirmzeit“, „Bildschirmzeit-Einstellungen sperren“. Den Code tippt die andere Person ein.",
                    "„App-Limits“, „Limit hinzufügen“: Kurzbefehle, 1 Minute, dazu „Am Ende des Limits blockieren“.",
                    "Und eins für \(Phone.names(store.data.phone?.rules.apps ?? [])): \(Phone.words((store.data.phone?.rules.daily ?? 90) + (store.data.phone?.rules.bonus ?? 60))). Das hält auch, wenn Ascend mal abgelaufen ist.",
                    "„Beschränkungen“, Käufe im App Store: „Apps löschen“ nicht erlauben.",
                ])
                Button { let on = store.data.phone?.bolted == true; store.update { $0.phone?.bolted = on ? nil : true } } label: {
                    HStack {
                        Text("Ist eingerichtet").font(.body.weight(.semibold))
                        Spacer(minLength: 8)
                        Tick(done: store.data.phone?.bolted == true)
                    }
                    .frame(minHeight: 64)
                }
                .buttonStyle(RowButton())
                .overlay(alignment: .top) { Hairline() }
                .overlay(alignment: .bottom) { Hairline() }
                .padding(.top, 30)
                Text("Probiere danach die Sperre nochmal aus.").font(.footnote).foregroundStyle(Ink.soft).padding(.top, 12)
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 36)
        }
        .scrollIndicators(.hidden)
        .background(.black)
        .navigationTitle("Kurzbefehle zusperren")
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: Ausschalten

/// Erst anmelden, einen Tag warten, dann 50 Liegestütze
struct PhoneExitView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var pushing = false
    @State private var over = false
    private let gate = PhoneGate.shared, cover = TaskWindow.shared

    var body: some View {
        TimelineView(.periodic(from: .now, by: 20)) { t in
            let now = Demo.isOn ? Demo.now : t.date
            VStack(alignment: .leading, spacing: 0) {
                if let p = store.data.phone {
                    Text(title(p, now)).font(.system(size: 36, weight: .bold)).fixedSize(horizontal: false, vertical: true).padding(.top, 20)
                    Text(text(p, now)).font(.title3).foregroundStyle(Ink.soft).fixedSize(horizontal: false, vertical: true).padding(.top, 10)
                    Spacer()
                    if p.ready(now) {
                        Button(p.fresh(now) ? "Ausschalten" : "\(Phone.exit) Liegestütze machen") { if p.fresh(now) { Task { await finish() } } else { pushing = true } }.buttonStyle(SolidButton())
                        Button("Doch behalten") { store.update { $0.phone?.change = nil } }.buttonStyle(SolidButton(quiet: true)).padding(.top, 10)
                    } else if p.change != nil, p.change?.rules == nil {
                        Button("Doch behalten") { store.update { $0.phone?.change = nil } }.buttonStyle(SolidButton())
                    } else {
                        HoldButton(title: "Ausschalten anmelden", note: "Fünf Sekunden halten", seconds: 5) { store.update { $0.phone?.leave(now: Demo.now) } }
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .padding(.horizontal, 24)
            .padding(.bottom, 16)
        }
        .background(.black)
        .navigationTitle("Ausschalten")
        .navigationBarTitleDisplayMode(.inline)
        .fullScreenCover(isPresented: $pushing) {
            ZStack {
                Horizon(rise: 0.2).ignoresSafeArea()
                VStack(spacing: 0) {
                    PushStep(goal: Phone.exit, live: cover.front, alive: {}) { n in
                        guard n >= Phone.exit, !over else { return }
                        over = true
                        pushing = false
                        Task { try? await Task.sleep(for: .seconds(0.8)); await finish() }
                    }
                    Button("Aufhören") { pushing = false }.font(.body.weight(.semibold)).frame(maxWidth: .infinity, minHeight: 56).buttonStyle(RowButton())
                }
                .padding(.horizontal, 24)
            }
            .foregroundStyle(.white)
        }
    }

    private func finish() async {
        guard await gate.face("Handyzeit ausschalten") else { over = false; return }
        gate.end()
        dismiss()
    }

    private func title(_ p: Phone, _ now: Date) -> String {
        if p.ready(now) { return p.fresh(now) ? "Wirklich ausschalten?" : "Jetzt geht es" }
        return p.change != nil && p.change?.rules == nil ? "Ist angemeldet" : "Willst du das wirklich?"
    }

    private func text(_ p: Phone, _ now: Date) -> String {
        if p.ready(now), !p.fresh(now), let c = p.change { return "Mach bis \(Phone.when(c.from.addingTimeInterval(Phone.window), now: now)) \(Phone.exit) Liegestütze. Danach ist nichts mehr gesperrt." }
        if p.ready(now) { return "Du hast es gerade erst eingerichtet, deshalb geht es noch sofort." }
        if let c = p.change, c.rules == nil { return "Ausschalten geht ab \(Phone.when(c.from, now: now)), drei Stunden lang. Verpasst du das, fängt es von vorn an." }
        return p.fresh(now) ? "Du hast es gerade erst eingerichtet, deshalb geht es noch sofort." : "Es dauert 24 Stunden und kostet danach \(Phone.exit) Liegestütze. Bis dahin gelten deine Regeln weiter."
    }
}

// MARK: Einrichten

/// Einmal durch: Apps, Minuten, dann die Sperre
struct PhoneSetup: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var rules = Phone.Rules(apps: [Phone.known[0]])
    @State private var path: [Int] = []

    var body: some View {
        NavigationStack(path: $path) {
            frame("Welche Apps?", "Sie gehen dann nur noch auf, wenn du vorher Minuten zahlst.", "Weiter", !rules.apps.isEmpty, { path = [1] }) {
                PhoneApps(apps: rules.apps) { rules.apps = $0 }
            }
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { dismiss() } } }
            .navigationDestination(for: Int.self) { n in
                if n == 1 {
                    frame("Wie viel am Tag?", "In den ersten 30 Minuten kannst du alles noch ändern. Danach wird es nur noch sofort strenger.", "Weiter", true, start) {
                        PhoneDials(rules: rules) { rules = $0 }
                    }
                } else {
                    PhoneLockView().toolbar { ToolbarItem(placement: .confirmationAction) { Button("Fertig") { dismiss() } } }.navigationBarBackButtonHidden()
                }
            }
        }
        .presentationBackground(.black)
    }

    private func start() {
        store.update { $0.phone = Phone(rules: rules, since: Demo.now) }
        path = [1, 2]
    }

    private func frame<C: View>(_ title: String, _ text: String, _ next: String, _ on: Bool, _ run: @escaping () -> Void, @ViewBuilder _ content: () -> C) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text(title).font(.largeTitle.weight(.bold)).accessibilityAddTraits(.isHeader)
                Text(text).foregroundStyle(Ink.soft).fixedSize(horizontal: false, vertical: true).padding(.top, 6).padding(.bottom, 22)
                content()
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 24)
        }
        .scrollIndicators(.hidden)
        .safeAreaInset(edge: .bottom) { Button(next, action: run).buttonStyle(SolidButton()).disabled(!on).padding(.horizontal, 24).padding(.top, 34).padding(.bottom, 12).background { LinearGradient(colors: [.black.opacity(0), .black.opacity(0.85), .black], startPoint: .top, endPoint: .bottom).ignoresSafeArea() } }
        .navigationBarTitleDisplayMode(.inline)
    }
}
