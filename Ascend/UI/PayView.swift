import SwiftUI

/// Minuten zahlen: eintippen, bestätigen, Face ID, offen. Das Licht am Horizont ist, was noch auf dem Konto liegt.
struct PayView: View {
    var reason: PhoneGate.Reason
    @Environment(AppStore.self) private var store
    @Environment(\.accessibilityReduceMotion) private var calm
    @State private var stage: Stage
    @State private var amount: PhoneAmount
    @State private var app: Phone.App?
    /// Die Liegestütze oder Aufgaben sind gemacht. Bricht Face ID ab, musst du sie nicht nochmal machen.
    @State private var earned = false
    @State private var busy = false
    /// Ascend kann die App nicht selbst öffnen
    @State private var stuck = false
    @State private var taps = 0
    @State private var missed = 0
    private let gate = PhoneGate.shared, cover = TaskWindow.shared

    private enum Stage: Equatable { case stop, amount, toll, paid(Date) }

    init(reason: PhoneGate.Reason) {
        self.reason = reason
        // Für die Bilder: -typed 15 ist schon getippt, -pay done ist schon bezahlt
        let d = Demo.value("-pay")
        _stage = State(initialValue: d == "done" ? .paid(Demo.now.addingTimeInterval(900)) : d == "toll" ? .toll : reason == .over ? .stop : .amount)
        _amount = State(initialValue: PhoneAmount(Demo.value("-typed").flatMap(Int.init) ?? 0))
    }

    private var rules: Phone.Rules { store.data.phone?.rules ?? Phone.Rules() }
    private var today: Day { Phone.day(Demo.now) }
    private var balance: Phone.Balance { store.data.phone?.balance(store.data, on: today) ?? .init(total: 0, used: 0, trained: false) }
    private var left: Int { balance.left }
    private var over: Bool { amount.minutes > left }

    var body: some View {
        ZStack {
            Horizon(rise: rise).ignoresSafeArea().animation(calm ? nil : .easeInOut(duration: 1), value: rise)
            VStack(spacing: 0) {
                switch stage {
                case .stop: stop
                case .amount: if left > 0 { pay } else { empty }
                case .toll: toll
                case let .paid(end): paid(end)
                }
            }
            .padding(.horizontal, 24)
            .transition(.opacity)
        }
        .foregroundStyle(.white)
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .sensoryFeedback(.selection, trigger: taps)
        .sensoryFeedback(.error, trigger: missed)
        .sensoryFeedback(.success, trigger: stage) { _, s in if case .paid = s { return true } else { return false } }
        .onAppear { if app == nil { app = rules.apps.first } }
    }

    private var rise: Double {
        if case .paid = stage { return 0.75 }
        // Unter dem letzten Knopf, sonst liefe die Linie durch die Schrift
        if left == 0 { return 0.02 }
        return 0.06 + 0.4 * Double(max(0, left - (over ? 0 : amount.minutes))) / Double(max(1, balance.total))
    }

    // MARK: Eintippen

    private var pay: some View {
        GeometryReader { g in
            let room = SumRoom(Double(g.size.height) * 0.86)
            VStack(spacing: 0) {
                VStack(spacing: 4) {
                    Text(title).font(.title2.weight(.bold)).accessibilityAddTraits(.isHeader)
                    Text("Auf deinem Konto: \(Phone.text(left))").foregroundStyle(.white.opacity(0.8))
                }
                .multilineTextAlignment(.center)
                .modifier(Readable())
                .padding(.top, 14)
                if rules.apps.count > 1 { chips.padding(.top, 16) }
                Spacer(minLength: 8)
                VStack(spacing: 0) {
                    Text(amount.typed.isEmpty ? "0" : amount.typed).font(.tall(min(132, room.line * 1.75))).contentTransition(.numericText())
                        .opacity(amount.typed.isEmpty ? 0.35 : 1).lineLimit(1).frame(height: min(118, room.line * 1.55))
                    Text(note).font(.body.weight(.semibold)).foregroundStyle(over ? Ink.gain : .white.opacity(0.85)).contentTransition(.numericText())
                }
                .animation(calm ? nil : .snappy(duration: 0.2), value: amount)
                .modifier(Readable())
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(amount.minutes) Minuten. \(note)")
                Spacer(minLength: 12)
                Pad(room: room, typed: amount.typed, press: { n in taps += 1; amount.press(n) }, back: { taps += 1; amount.back() }, enter: nil)
                Button(action: confirm) { Label("Bestätigen", systemImage: "faceid") }
                    .buttonStyle(SolidButton()).disabled(amount.minutes == 0 || over || busy).padding(.top, 10)
                Button("Doch nicht") { gate.close() }.font(.body.weight(.semibold)).frame(maxWidth: .infinity, minHeight: 52).buttonStyle(RowButton()).modifier(Readable())
            }
        }
    }

    private var title: String {
        guard reason == .blocked else { return "Minuten zahlen" }
        return rules.apps.count == 1 ? "\(rules.apps[0].name) ist zu" : "Erst zahlen"
    }

    private var note: String {
        if amount.minutes == 0 { return "Minuten" }
        return over ? "So viel ist nicht mehr da" : left == amount.minutes ? "Danach ist es leer" : "Danach bleiben \(Phone.text(left - amount.minutes))"
    }

    private var chips: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                ForEach(rules.apps) { a in
                    let on = a == app
                    Button { taps += 1; app = a } label: {
                        Text(a.name).font(.subheadline.weight(.semibold)).foregroundStyle(on ? .black : .white).padding(.horizontal, 16).frame(minHeight: 44).modifier(Pill(solid: on)).contentShape(.capsule)
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(on ? .isSelected : [])
                }
            }
            .frame(minWidth: 0)
        }
        .scrollIndicators(.hidden)
        .scrollClipDisabled()
    }

    // MARK: Ablauf

    private func confirm() {
        guard amount.minutes > 0, !over else { missed += 1; return }
        if rules.toll != nil, !earned { go(.toll) } else { Task { await settle() } }
    }

    private func settle() async {
        guard !busy else { return }
        busy = true
        defer { busy = false }
        guard await gate.pay(amount.minutes, app) else {
            missed += 1
            go(.amount)
            return
        }
        go(.paid(store.data.phone?.open(Demo.now) ?? Demo.now))
        try? await Task.sleep(for: .seconds(1.2))
        await open()
    }

    private func open() async {
        guard let app, await gate.launch(app) else { withAnimation { stuck = true }; return }
        // Erst wenn iOS gewechselt hat, sonst blitzt Ascend noch einmal auf
        try? await Task.sleep(for: .seconds(0.8))
        gate.close()
    }

    private func go(_ s: Stage) { withAnimation(calm ? nil : .easeInOut(duration: 0.3)) { stage = s } }

    /// So viele Liegestütze oder Aufgaben sind geschafft
    private func count(_ n: Int) {
        guard n >= rules.count, !earned else { return }
        earned = true
        Task {
            try? await Task.sleep(for: .seconds(0.6))
            // Erst die Kamera abgeben, Face ID braucht dieselbe
            go(.amount)
            try? await Task.sleep(for: .seconds(0.7))
            await settle()
        }
    }

    // MARK: Seiten

    @ViewBuilder
    private var toll: some View {
        Text("\(amount.minutes) Minuten für \(Phone.toll(rules.toll, rules.count))").font(.headline).padding(.top, 18).modifier(Readable())
        if rules.toll == .push {
            PushStep(goal: rules.count, live: cover.front, alive: {}, count: count)
        } else {
            MathStep(goal: rules.count, alive: {}, count: count)
        }
        Button("Doch nicht") { gate.close() }.font(.body.weight(.semibold)).frame(maxWidth: .infinity, minHeight: 56).buttonStyle(RowButton()).modifier(Readable())
    }

    private func paid(_ end: Date) -> some View {
        VStack(spacing: 0) {
            Spacer()
            Image(systemName: "checkmark").font(.system(size: 54, weight: .semibold)).foregroundStyle(.black).frame(width: 124, height: 124).background(.white, in: .circle)
                .symbolEffect(.bounce, value: stage).accessibilityHidden(true)
            Text("Bezahlt").font(.largeTitle.weight(.bold)).padding(.top, 26)
            Text("Offen bis \(Bedtime.text(Bedtime.hour(end, Day(end)))) Uhr").font(.title3.weight(.semibold)).padding(.top, 4)
            Spacer()
            if stuck {
                Text("Geh jetzt selbst rein. Ascend kann \(app?.name ?? "die App") nicht für dich öffnen.").multilineTextAlignment(.center).padding(.bottom, 16)
                Button("Fertig") { gate.close() }.buttonStyle(SolidButton()).padding(.bottom, 12)
            }
        }
        .modifier(Readable())
        .accessibilityElement(children: .contain)
    }

    /// Das Konto ist leer
    @ViewBuilder
    private var empty: some View {
        words(balance.total == 0 ? "Heute ist zu" : "Für heute ist Schluss", "Morgens um 4 Uhr ist dein Konto wieder voll." + (balance.trained || rules.bonus == 0 ? "" : " Oder du trainierst jetzt, das bringt \(Phone.words(rules.bonus))."))
        if !balance.trained, rules.bonus > 0 {
            Button("Zum Training") { Way.shared.training = true; gate.close() }.buttonStyle(SolidButton())
            Button("Dann eben nicht") { gate.close() }.font(.body.weight(.semibold)).frame(maxWidth: .infinity, minHeight: 56).buttonStyle(RowButton()).modifier(Readable())
        } else {
            Button("Okay") { gate.close() }.buttonStyle(SolidButton()).padding(.bottom, 12)
        }
    }

    /// Die Zeit ist um
    @ViewBuilder
    private var stop: some View {
        words("Zeit ist um", left > 0 ? "Auf deinem Konto sind noch \(Phone.words(left))." : "Dein Konto ist für heute leer.")
        Button("Fertig für jetzt") { gate.close() }.buttonStyle(SolidButton())
        Button(left > 0 ? "Nochmal zahlen" : "Was jetzt?") { go(.amount) }.font(.body.weight(.semibold)).frame(maxWidth: .infinity, minHeight: 56).buttonStyle(RowButton()).modifier(Readable())
    }

    private func words(_ title: String, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Spacer()
            Text(title).font(.system(size: 44, weight: .bold)).accessibilityAddTraits(.isHeader)
            Text(text).font(.title3).foregroundStyle(.white.opacity(0.85)).fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .modifier(Readable())
        .padding(.bottom, 28)
    }
}
