import SwiftUI

/// Der Tab Handyzeit: was heute noch auf dem Konto liegt, und die Regeln dazu
struct PhoneView: View {
    /// Zum Tab Training
    var train: () -> Void
    @Environment(AppStore.self) private var store
    @State private var setup = Demo.value("-phone") == "setup"
    @State private var path: [PhonePage] = PhonePage(rawValue: Demo.value("-page") ?? "").map { [$0] } ?? []
    private let gate = PhoneGate.shared

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                if let p = store.data.phone {
                    // Zählt nur, solange etwas offen ist
                    TimelineView(.periodic(from: .now, by: p.open(Demo.now) == nil ? 30 : 1)) { t in page(p, Demo.isOn ? Demo.now : t.date) }
                } else {
                    intro
                }
            }
            .scrollIndicators(.hidden)
            .modifier(DemoScroll())
            .modifier(TopEdge())
            .background(.black)
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: PhonePage.self) { $0.view }
        }
        .sheet(isPresented: $setup) { PhoneSetup() }
    }

    // MARK: Noch nicht eingerichtet

    private var intro: some View {
        VStack(alignment: .leading, spacing: 0) {
            ScreenTitle("Handyzeit")
            Text("TikTok und Co. gehen erst auf, wenn du Minuten dafür zahlst.").font(.title2.weight(.semibold)).padding(.top, 10).fixedSize(horizontal: false, vertical: true)
            Horizon(rise: 0.42).frame(height: 210)
                .mask { LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.35), .init(color: .black, location: 0.75), .init(color: .clear, location: 1)], startPoint: .top, endPoint: .bottom) }
                .padding(.horizontal, -24)
            fact("1 Std. 30 Min.", "hast du jeden Tag. Du tippst ein, wie viele du davon nimmst, und zahlst mit Face ID.")
            fact("+ 1 Std.", "kommt dazu, sobald du trainiert hast.")
            fact("24 Stunden", "dauert es, bis du etwas lockern kannst. Ausschalten kostet dann noch 50 Liegestütze.")
            Button("Einrichten") { setup = true }.buttonStyle(SolidButton()).padding(.top, 26)
        }
        .padding(.horizontal, 24)
        .padding(.bottom, 36)
    }

    private func fact(_ value: String, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value).font(.tall(34))
            Text(text).foregroundStyle(Ink.soft).fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .top) { Hairline() }
        .accessibilityElement(children: .combine)
    }

    // MARK: Konto

    private func page(_ p: Phone, _ now: Date) -> some View {
        let day = Phone.day(now), b = p.balance(store.data, on: day), end = p.open(now)
        return VStack(alignment: .leading, spacing: 0) {
            head(p, b, end, now)
            VStack(alignment: .leading, spacing: 0) {
                buttons(p, b, end)
                if p.asked == nil || p.broken == true { alarm(p).padding(.top, 22) }
                VStack(spacing: 0) {
                    Hairline()
                    Button { if !b.trained { train() } } label: { training(p, b) }.buttonStyle(RowButton())
                    Hairline()
                    NavigationLink(value: PhonePage.rules) { row("Gesperrt", Phone.names(p.rules.apps)) }.buttonStyle(RowButton())
                    Hairline()
                    if let c = p.change { waiting(c, p, now); Hairline() }
                }
                .padding(.top, 26)
                week(p, day).padding(.top, 34)
            }
            .padding(.horizontal, 24)
        }
        .padding(.bottom, 36)
        .animation(.snappy, value: p)
    }

    /// Je mehr noch da ist, desto höher steht das Licht
    private func head(_ p: Phone, _ b: Phone.Balance, _ end: Date?, _ now: Date) -> some View {
        // Ist etwas offen, geht die Sonne mit der gezahlten Zeit unter
        let share = end.map { min(1, max(0, $0.timeIntervalSince(now) / Double(max(1, p.paid.last?.minutes ?? 1) * 60))) } ?? Double(b.left) / Double(max(1, b.total))
        return ZStack(alignment: .topLeading) {
            Horizon(rise: 0.05 + 0.27 * share)
                .mask { LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.3), .init(color: .black, location: 0.74), .init(color: .clear, location: 1)], startPoint: .top, endPoint: .bottom) }
                .animation(.easeInOut(duration: 1), value: share)
            VStack(alignment: .leading, spacing: 0) {
                ScreenTitle("Handyzeit")
                Group {
                    if let end {
                        big("\(p.paid.last?.app ?? "Offen")\(p.paid.last?.app == nil ? "" : " ist offen")", Phone.left(end.timeIntervalSince(now)), "Bis \(Bedtime.text(Bedtime.hour(end, Day(end)))) Uhr, dann ist wieder zu")
                    } else {
                        big("Auf deinem Konto", "\(b.left)", b.left == 0 ? "Neue Minuten gibt es um 4 Uhr" : b.used == 0 ? "Minuten, heute noch nichts gezahlt" : "von \(b.total) Minuten")
                    }
                }
                .padding(.top, 8)
            }
            .padding(.horizontal, 24)
        }
        .frame(maxWidth: .infinity, minHeight: 384, alignment: .topLeading)
    }

    private func big(_ name: String, _ value: String, _ note: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(name).font(.body.weight(.semibold))
            Text(value).font(.tall(150)).tracking(-1).lineLimit(1).minimumScaleFactor(0.5).contentTransition(.numericText(countsDown: true)).padding(.leading, -4).frame(height: 132)
            Text(note).font(.body.weight(.semibold)).contentTransition(.numericText())
        }
        .modifier(Readable())
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private func buttons(_ p: Phone, _ b: Phone.Balance, _ end: Date?) -> some View {
        if end != nil, let a = p.rules.apps.first(where: { $0.name == p.paid.last?.app }), a.link != nil {
            Button("\(a.name) öffnen") { Task { _ = await gate.launch(a) } }.buttonStyle(SolidButton())
            if b.left > 0 { Button("Nachzahlen") { gate.ask() }.buttonStyle(SolidButton(quiet: true)).padding(.top, 10) }
        } else if b.left > 0 {
            Button("Minuten zahlen") { gate.ask() }.buttonStyle(SolidButton())
        }
    }

    /// Ohne den Kurzbefehl geht alles einfach auf
    private func alarm(_ p: Phone) -> some View {
        NavigationLink(value: PhonePage.lock) {
            HStack(alignment: .center, spacing: 14) {
                Image(systemName: "lock.open.fill").font(.system(size: 20, weight: .semibold))
                VStack(alignment: .leading, spacing: 2) {
                    Text(p.broken == true ? "Deine Sperre ist aus" : "Die Sperre fehlt noch").font(.body.weight(.semibold))
                    Text(p.broken == true ? "Beim letzten Mal hat sie sich nicht gemeldet. Richte sie neu ein." : "Einmal in Kurzbefehle einrichten, dauert eine Minute.").font(.subheadline).opacity(0.7).fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 4)
                Image(systemName: "chevron.right").font(.footnote.weight(.bold)).opacity(0.5)
            }
            .multilineTextAlignment(.leading)
            .foregroundStyle(.black)
            .padding(18)
            .background(.white, in: .rect(cornerRadius: 24))
            .contentShape(.rect)
        }
        .buttonStyle(RowButton())
    }

    private func training(_ p: Phone, _ b: Phone.Balance) -> some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Training").font(.body.weight(.semibold))
                Text(b.trained ? "Heute \(Phone.text(p.rules.bonus)) dazu bekommen" : "Bringt heute \(Phone.text(p.rules.bonus)) mehr").font(.subheadline).foregroundStyle(Ink.soft)
            }
            Spacer(minLength: 8)
            Tick(done: b.trained)
        }
        .frame(minHeight: 72)
        .accessibilityElement(children: .combine)
    }

    private func row(_ name: String, _ note: String) -> some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 2) {
                Text(name).font(.body.weight(.semibold))
                Text(note).font(.subheadline).foregroundStyle(Ink.soft).lineLimit(1)
            }
            Spacer(minLength: 8)
            Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(Ink.faint)
        }
        .frame(minHeight: 72)
        .accessibilityElement(children: .combine)
    }

    /// Eine Lockerung, die erst noch kommt
    private func waiting(_ c: Phone.Change, _ p: Phone, _ now: Date) -> some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 2) {
                Text(c.rules == nil ? p.ready(now) ? "Du kannst jetzt ausschalten" : "Ausschalten angemeldet" : "Neue Regeln").font(.body.weight(.semibold))
                Text(p.ready(now) ? "Bis \(Phone.when(c.from.addingTimeInterval(Phone.window), now: now))" : "Ab \(Phone.when(c.from, now: now))").font(.subheadline).foregroundStyle(Ink.soft)
            }
            Spacer(minLength: 8)
            Button("Zurücknehmen") { store.update { $0.phone?.change = nil } }.font(.subheadline.weight(.semibold)).frame(minHeight: 44).buttonStyle(RowButton())
        }
        .frame(minHeight: 72)
    }

    // MARK: Woche

    private func week(_ p: Phone, _ day: Day) -> some View {
        let w = p.week(store.data, day), top = Double(max(30, w.map { max($0.balance.total, $0.balance.used) }.max() ?? 90))
        let real = w.filter { $0.day >= Phone.day(p.since) }, mean = real.isEmpty ? 0 : real.reduce(0) { $0 + $1.balance.used } / real.count
        return VStack(alignment: .leading, spacing: 0) {
            Section_(title: "Letzte 7 Tage")
            Text(mean == 0 ? "Noch nichts gezahlt" : "Im Schnitt \(Phone.text(mean)) am Tag").foregroundStyle(Ink.soft).padding(.top, 2)
            HStack(alignment: .bottom, spacing: 10) {
                ForEach(w, id: \.day.index) { x in
                    VStack(spacing: 8) {
                        ZStack(alignment: .bottom) {
                            Capsule().fill(Ink.fill).frame(height: 130 * Double(x.balance.total) / top)
                            if x.balance.used > 0 { Capsule().fill(x.day == day ? Color.white : Color.white.opacity(0.55)).frame(height: max(10, 130 * Double(x.balance.used) / top)) }
                        }
                        .frame(maxWidth: .infinity, minHeight: 130, alignment: .bottom)
                        Text(["Mo", "Di", "Mi", "Do", "Fr", "Sa", "So"][x.day.weekday]).font(.caption.weight(.semibold)).foregroundStyle(x.day == day ? Color.white : Ink.soft)
                    }
                    .accessibilityElement()
                    .accessibilityLabel("\(x.day.longName): \(x.balance.used) von \(x.balance.total) Minuten")
                }
            }
            .padding(.top, 18)
        }
    }
}

/// Die Seiten hinter dem Tab
enum PhonePage: String, Hashable {
    case rules, apps, lock, wall, exit

    @MainActor @ViewBuilder
    var view: some View {
        switch self {
        case .rules: PhoneRulesView()
        case .apps: PhoneAppsPage()
        case .lock: PhoneLockView()
        case .wall: PhoneWallView()
        case .exit: PhoneExitView()
        }
    }
}
