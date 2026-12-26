import SwiftUI

/// Der Wecker mit seinen Zeiten. Bringt keine eigene Navigation mit.
struct WakeView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.openURL) private var openURL
    @Environment(\.dynamicTypeSize) private var type
    @State private var blocked = false
    private let service = AlarmService.shared

    private var wake: Wake { store.data.settings.wake ?? Wake(work: false) }
    private var ends: Date? { Install.ends }

    var body: some View {
        ScrollView {
            // Jede Minute neu, damit „in 8 Stunden“ stimmt
            TimelineView(.everyMinute) { _ in content(Demo.now) }
        }
        .scrollIndicators(.hidden)
        .modifier(DemoScroll())
        .background(.black)
        .navigationTitle("Wecker")
        .navigationBarTitleDisplayMode(.inline)
        .tint(Ink.gain)
        .task { service.sync() }
        .alert("Ascend darf keinen Wecker stellen", isPresented: $blocked) {
            Button("Einstellungen öffnen") { if let u = URL(string: UIApplication.openSettingsURLString) { openURL(u) } }
            Button("Abbrechen", role: .cancel) {}
        } message: {
            Text("Schalte in den iPhone-Einstellungen unter Ascend „Wecker“ ein.")
        }
    }

    private func content(_ now: Date) -> some View {
        let next = Wake.next(store.data, now: now), day = Wake.morning(store.data, now: now)
        return VStack(alignment: .leading, spacing: 0) {
            head(next, now)
            VStack(alignment: .leading, spacing: 0) {
                if service.access == .denied, store.data.settings.wake != nil { shut.padding(.bottom, 18) }
                if service.rings.contains(where: { $0.kind == .nap && $0.at > now }) {
                    Button("Ich bin wach") { Task { await service.up() } }.buttonStyle(SolidButton()).padding(.bottom, 26)
                }
                if let u = Wake.early(store.data, now: now) {
                    Button("Schon wach? Jetzt erledigen") { service.start(u) }.buttonStyle(SolidButton()).padding(.bottom, 26)
                }
                Hairline()
                row("Schultage", "Mo bis Fr, ohne Ferien", false)
                Hairline()
                row("Freie Tage", "Wochenende und Ferien", true)
                Hairline()
                single(day, Day(now))
                Hairline()
                chore
                Hairline()
                CountButton(title: "In 10 Sekunden testen", seconds: 10) { await ring() }.padding(.top, 26)
                if let n = wake.task {
                    Button("Nur die Liegestütze ausprobieren") { service.start(Wake.Duty(goal: n, since: Date(), kind: .drill)) }
                        .font(.subheadline.weight(.semibold)).frame(maxWidth: .infinity, minHeight: 48).buttonStyle(RowButton()).padding(.top, 6)
                }
                notes(next, now).padding(.top, 20)
            }
            .padding(.horizontal, 24)
        }
        .padding(.bottom, 36)
        .animation(.snappy, value: store.data.settings)
    }

    private func ring() async -> Bool {
        let ok = await service.test(after: 10)
        if !ok { blocked = service.access == .denied }
        return ok
    }

    // MARK: Oben: der nächste Morgen

    /// Je näher er rückt, desto höher steht das erste Licht
    private func head(_ next: (day: Day, hour: Double)?, _ now: Date) -> some View {
        let nap = service.rings.first { $0.kind == .nap && $0.at > now }
        let at = nap?.at ?? next.map { Bedtime.date($0.hour, $0.day) }
        let hours = at.map { $0.timeIntervalSince(now) / 3600 } ?? 24
        return ZStack(alignment: .topLeading) {
            if at != nil {
                Horizon(rise: 0.25 + 0.40 * (1 - min(1, max(0, hours / 10))))
                    .mask { LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.3), .init(color: .black, location: 0.74), .init(color: .clear, location: 1)], startPoint: .top, endPoint: .bottom) }
                    .transition(.opacity)
            }
            VStack(alignment: .leading, spacing: 0) {
                if let nap {
                    big("Nochmal", Bedtime.text(Bedtime.hour(nap.at, Day(nap.at))), Wake.left(nap.at.timeIntervalSince(now)))
                } else if let next, let at {
                    big(title(next.day, Day(now)), Bedtime.text(next.hour), hours < 48 ? Wake.left(at.timeIntervalSince(now)) : "Bis dahin ist frei")
                } else {
                    Text("Kein Wecker").font(.title.weight(.bold)).accessibilityAddTraits(.isHeader)
                    Text("Er klingelt auch bei Stumm und „Nicht stören“. \(after)")
                        .foregroundStyle(Ink.soft).fixedSize(horizontal: false, vertical: true).padding(.top, 6)
                }
            }
            .padding(.horizontal, 24)
            .padding(.top, 12)
        }
        .frame(maxWidth: .infinity, minHeight: at == nil ? 150 : 330, alignment: .topLeading)
    }

    private func title(_ day: Day, _ today: Day) -> String {
        let n = Wake.name(day, today: today)
        return day - today >= 7 ? "\(day.longName), \(n)" : n
    }

    private func big(_ name: String, _ time: String, _ left: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(name).font(.body.weight(.semibold))
            Text(time).font(.tall(150)).tracking(-1).lineLimit(1).minimumScaleFactor(0.6).contentTransition(.numericText()).padding(.leading, -4).frame(height: 132)
            Text(left).font(.body.weight(.semibold)).contentTransition(.numericText())
        }
        .modifier(Readable())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(name) klingelt es um \(time) Uhr, \(left)")
    }

    // MARK: Zeiten

    private func row(_ name: String, _ note: String, _ free: Bool) -> some View {
        let on = free ? wake.free : wake.work
        return line {
            two(name, note)
        } value: {
            if on { picker(name, time(free)) }
            Toggle(name, isOn: Binding(get: { on }, set: { v in Task { await turn(free, v) } })).labelsHidden()
        }
    }

    /// Bei großer Schrift steht der Text über den Reglern
    private func line<A: View, B: View>(@ViewBuilder _ text: () -> A, @ViewBuilder value: () -> B) -> some View {
        let row = type.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8)) : AnyLayout(HStackLayout(spacing: 12))
        return row {
            text().frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: 12) { value() }
        }
        .padding(.vertical, 10)
        .frame(minHeight: 76)
    }

    private func two(_ title: String, _ note: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(title).font(.body.weight(.semibold))
            Text(note).font(.subheadline).foregroundStyle(Ink.soft)
        }
        .multilineTextAlignment(.leading)
        .fixedSize(horizontal: false, vertical: true)
    }

    private func turn(_ free: Bool, _ on: Bool) async {
        if on, !(await service.allow()) { blocked = true; return }
        store.update { Wake.set(&$0, free: free, on, from: Wake.morning($0, now: Demo.now)) }
    }

    // MARK: Nur einmal anders

    private enum Way: String, CaseIterable { case usual = "Wie immer", other = "Andere Zeit", none = "Kein Wecker" }

    private func single(_ day: Day, _ today: Day) -> some View {
        let o = wake.once.flatMap { $0.day == day ? $0 : nil }, way: Way = o == nil ? .usual : o?.hour == nil ? .none : .other
        let usual = Bedtime.wake(store.data, on: day).hour
        return line {
            two(day == today ? "Nur heute" : "Nur morgen", "\(day.longName), \(day.dayMonth)")
        } value: {
            if o?.hour != nil { picker("Nur dieses Mal", clock({ o?.hour ?? usual }) { h in store.update { $0.settings.wake?.once = .init(day: day, hour: h) } }) }
            Menu {
                Picker("Nur dieses Mal", selection: Binding(get: { way }, set: { w in Task { await choose(w, day, usual) } })) {
                    ForEach(Way.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
            } label: {
                HStack(spacing: 5) {
                    if way != .other { Text(way.rawValue) }
                    Image(systemName: "chevron.up.chevron.down").font(.system(size: 12, weight: .semibold))
                }
                .foregroundStyle(way == .usual ? Ink.soft : .white)
                .frame(minWidth: 44, minHeight: 44, alignment: .trailing)
                .contentShape(.rect)
            }
            .accessibilityLabel("Nur dieses Mal")
            .accessibilityValue(way.rawValue)
        }
    }

    private func choose(_ w: Way, _ day: Day, _ usual: Double) async {
        if w == .other, !(await service.allow()) { blocked = true; return }
        store.update { d in
            if d.settings.wake == nil { d.settings.wake = Wake(work: false) }
            switch w {
            case .usual: d.settings.wake?.once = nil
            case .none: Wake.once(&d, day, nil)
            // Damit gleich etwas dasteht, eine halbe Stunde früher als sonst
            case .other: d.settings.wake?.once = .init(day: day, hour: max(4, usual - 0.5))
            }
        }
    }

    // MARK: Aufgabe

    /// Ausmachen allein reicht dann nicht
    private var chore: some View {
        line {
            two("Aufgabe", wake.task == nil ? "Damit du wirklich aufstehst" : "Klingelt wieder, bis sie geschafft ist")
        } value: {
            Menu {
                Picker("Aufgabe", selection: Binding(get: { wake.task ?? 0 }, set: { n in
                    store.update { d in
                        var w = d.settings.wake ?? Wake(work: false)
                        w.task = n == 0 ? nil : n
                        d.settings.wake = w
                    }
                })) {
                    Text("Keine").tag(0)
                    ForEach(Wake.goals, id: \.self) { Text("\($0) Liegestütze").tag($0) }
                }
            } label: {
                HStack(spacing: 5) {
                    Text(wake.task.map { "\($0) Liegestütze" } ?? "Keine")
                    Image(systemName: "chevron.up.chevron.down").font(.system(size: 12, weight: .semibold))
                }
                .foregroundStyle(wake.task == nil ? Ink.soft : .white)
                .frame(minWidth: 44, minHeight: 44, alignment: .trailing)
                .contentShape(.rect)
            }
            .accessibilityLabel("Aufgabe")
            .accessibilityValue(wake.task.map { "\($0) Liegestütze" } ?? "Keine")
        }
    }

    // MARK: Uhrzeit wählen

    private func time(_ free: Bool) -> Binding<Date> {
        clock({ (free ? store.data.settings.wakeFree : store.data.settings.wakeWork) ?? (free ? 9 : 6.5) }) { h in
            store.update { if free { $0.settings.wakeFree = h } else { $0.settings.wakeWork = h } }
        }
    }

    private static func date(_ h: Double) -> Date { Bedtime.date(h, Day(2027, 1, 20)) }

    private func clock(_ get: @escaping () -> Double, _ set: @escaping (Double) -> Void) -> Binding<Date> {
        Binding(get: { Self.date(get()) }, set: { v in
            let c = Calendar.current.dateComponents([.hour, .minute], from: v)
            set(Double(c.hour ?? 7) + Double(c.minute ?? 0) / 60)
        })
    }

    private func picker(_ name: String, _ time: Binding<Date>) -> some View {
        DatePicker(name, selection: time, in: Self.date(4)...Self.date(12), displayedComponents: .hourAndMinute).labelsHidden().tint(.white)
    }

    // MARK: Gut zu wissen

    /// Was nach dem Ausmachen passiert. Die Mitteilung kommt nur, wenn du sie willst.
    private var after: String {
        let s = store.data.settings, sends = s.morningReminder && News.waits(store.data)
        if let n = wake.task { return "Ausmachen bringt nur drei Minuten Ruhe. Erst nach \(n) Liegestützen bleibt er still\(sends ? ", dann kommt dein Morgen" : ""). Die Kamera vom iPhone zählt mit, auch im Dunkeln." }
        return "Machst du ihn aus, weiß Ascend, dass du wach bist\(sends ? ", und schickt dir deinen Morgen" : "")."
    }

    /// Ohne Erlaubnis klingelt nichts, deshalb steht das ganz oben
    private var shut: some View {
        Button { if let u = URL(string: UIApplication.openSettingsURLString) { openURL(u) } } label: {
            HStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Der Wecker ist gesperrt").font(.body.weight(.semibold))
                    Text("Tipp hier und schalte ihn für Ascend ein, sonst klingelt nichts.").font(.subheadline)
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 8)
                Image(systemName: "arrow.up.forward").font(.system(size: 17, weight: .semibold))
            }
            .foregroundStyle(.black)
            .padding(18)
            .background(.white, in: .rect(cornerRadius: 24))
            .contentShape(.rect)
        }
        .buttonStyle(RowButton())
    }

    private func notes(_ next: (day: Day, hour: Double)?, _ now: Date) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            if service.trouble { Text("iOS hat den Wecker nicht angenommen. Stell bis dahin den normalen.").foregroundStyle(.white) }
            if let next {
                let at = Bedtime.date(next.hour, next.day)
                if let ends, at > ends {
                    Text("Ascend läuft vorher ab, am \(Day(ends).dayMonth). Mach es bis dahin neu aufs iPhone, sonst klingelt vielleicht nichts.").foregroundStyle(.white)
                } else if next.day - Day(now) >= Wake.ahead {
                    Text("Ins iPhone kommt er in der Woche davor. Öffne Ascend ab dem \((next.day - Wake.ahead + 1).dayMonth) einmal.")
                } else if service.rings.contains(where: { abs($0.at.timeIntervalSince(at)) < 1 }) {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Image(systemName: "checkmark").font(.system(size: 11, weight: .bold)).foregroundStyle(Ink.gain).accessibilityHidden(true)
                        Text("Steht im iPhone. Er klingelt auch, wenn Ascend zu ist.")
                    }
                }
                Text(after)
            }
            Text("Lass für die Schule am Anfang deinen normalen Wecker noch dazu an, bis du siehst, dass dieser hier klappt.")
        }
        .font(.footnote).foregroundStyle(Ink.soft).fixedSize(horizontal: false, vertical: true)
    }
}

/// Erstes Licht hinter dem Horizont, 0 ist tief in der Nacht
struct Horizon: View, Animatable {
    var rise: Double

    var animatableData: Double {
        get { rise }
        set { rise = newValue }
    }

    var body: some View {
        Canvas(opaque: true) { c, size in Sunrise.draw(&c, size, rise) }.accessibilityHidden(true)
    }
}

/// Knopf, der nach dem Antippen herunterzählt, damit du das iPhone sperren kannst
struct CountButton: View {
    var title: String
    var seconds: Int
    /// false heißt: Es ging nicht
    var start: () async -> Bool
    @State private var left = 0

    var body: some View {
        Button(left > 0 ? "Sperr jetzt dein iPhone, \(left)" : title) {
            guard left == 0 else { return }
            Task { if await start() { left = seconds } }
        }
        .buttonStyle(SolidButton(quiet: true))
        .contentTransition(.numericText(countsDown: true))
        .animation(.snappy, value: left)
        .task(id: left) {
            guard left > 0 else { return }
            try? await Task.sleep(for: .seconds(1))
            if !Task.isCancelled { left -= 1 }
        }
    }
}
