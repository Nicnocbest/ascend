import SwiftUI

extension AppStore {
    /// So viele Sätze Rudern kommen heute in diesem Training wegen deiner Haltung dazu
    func rowed(_ list: [Exercise]) -> Int {
        // Ein angefangenes Training behält, womit es losging
        if let d = data.draft, d.runs(on: today) { return (d.extra ?? [:]).values.reduce(0, +) }
        let plain = Dosing.doses(data, list, form: form.form, phase: phase)
        return zip(doses(list), plain).reduce(0) { $0 + $1.0.sets - $1.1.sets }
    }
}

// MARK: Startseite

/// „Haltung“ auf Home: was gerade gemessen wird oder was heute zusammenkam
struct PostureRow: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dynamicTypeSize) private var type
    private let service = PostureService.shared

    var body: some View {
        Button { Way.shared.open = .posture } label: {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Haltung").font(.body.weight(.semibold))
                    Text(detail).font(.subheadline).foregroundStyle(Ink.soft).lineLimit(type.isAccessibilitySize ? 3 : 1).minimumScaleFactor(0.85)
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 12)
                Image(systemName: "chevron.right").font(.system(size: 14, weight: .semibold)).foregroundStyle(Ink.faint)
            }
            .frame(minHeight: 72)
        }
        .buttonStyle(RowButton())
    }

    private var detail: String {
        let x = service.today(store.data, store.today), percent = "\(x.percent)\(Num.gap)%"
        if service.active, service.held { return "Pause, solange du trainierst" }
        switch service.phase {
        case .waiting: return "Wartet auf deine AirPods"
        case .paused: return "Kurz angehalten"
        case .on:
            if service.flat { return "Im Liegen zählt es nicht" }
            if service.state != .good { return "Jetzt krumm, \(service.angle)° nach vorn" }
            return x.total < 60 ? "Du sitzt gerade" : "Du sitzt gerade, heute \(percent)"
        case .off:
            if Posture.advised(x) { return "Heute viel krumm, mach drei Minuten Übungen" }
            if x.total >= 60 { return "Heute \(percent) gerade in \(Posture.time(x.total))" }
            let w = Posture.week(store.data, until: store.today)
            return w.sum.total >= 60 ? "In den letzten 7 Tagen \(w.sum.percent)\(Num.gap)% gerade" : "Mit den AirPods messen, wie gerade du sitzt"
        }
    }
}

// MARK: Training

/// Steht im Training, wenn Rudern dazugekommen ist
struct PostureHint: View {
    var sets: Int
    @Environment(AppStore.self) private var store
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        Button { Way.shared.open = .posture } label: {
            HStack(spacing: 14) {
                Image(systemName: "figure.seated.side").font(.system(size: 16, weight: .semibold)).frame(width: 38, height: 38).background(Ink.fill, in: .circle)
                VStack(alignment: .leading, spacing: 1) {
                    Text(Posture.why(sets)).font(.subheadline.weight(.semibold))
                    Text("Zuletzt warst du \(Posture.week(store.data, until: store.today).sum.percent)\(Num.gap)% der Zeit gerade.").font(.subheadline).foregroundStyle(Ink.soft)
                }
                .multilineTextAlignment(.leading)
                .lineLimit(type.isAccessibilitySize ? nil : 1)
                .minimumScaleFactor(0.85)
                Spacer(minLength: 0)
            }
            .contentShape(.rect)
        }
        .buttonStyle(RowButton())
        .accessibilityElement(children: .combine)
        .accessibilityHint("Zeigt deine Haltung")
    }
}

// MARK: Seite

extension ScienceGroup {
    static let posture = ScienceGroup(id: "posture", title: "Haltung", list: Science.posture)
}

/// Oben live, darunter heute und die letzten sieben Tage
struct PostureView: View {
    private enum Page: Hashable { case rules, science, log }

    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    /// Erst beim Öffnen gebaut, die Figur ist groß
    @State private var stage: BustStage?
    @State private var pages: [Page] = []
    @State private var fitting = false
    @State private var drilling = false
    @State private var pausing = false
    @State private var picked: Day?
    private let service = PostureService.shared

    private var fitted: Bool { store.data.fit != nil }
    private var now: PostureDay { service.today(store.data, store.today) }

    var body: some View {
        stack
            .confirmationDialog("Wie lange Pause?", isPresented: $pausing, titleVisibility: .visible) { breaks }
            .fullScreenCover(isPresented: $fitting, onDismiss: link) { if let stage { PostureFitView(stage: stage) } }
            .fullScreenCover(isPresented: $drilling) { DrillView() }
            .onAppear(perform: open)
            // Beim Einmessen bewegt sich dieselbe Figur weiter
            .onDisappear { if !fitting { service.onPose = nil } }
    }

    private var stack: some View {
        NavigationStack(path: $pages) {
            page
                .navigationTitle("Haltung")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Fertig") { dismiss() } } }
                .navigationDestination(for: Page.self) { p in
                    switch p {
                    case .rules: PostureRulesView(refit: { fitting = true }, log: { pages.append(.log) })
                    case .science: ScienceView(groups: [.posture])
                    case .log: PostureLogView()
                    }
                }
        }
    }

    @ViewBuilder private var breaks: some View {
        Button("5 Minuten") { service.pause(5) }
        Button("15 Minuten") { service.pause(15) }
        Button("30 Minuten") { service.pause(30) }
        Button("1 Stunde") { service.pause(60) }
        Button("Abbrechen", role: .cancel) {}
    }

    private func open() {
        if stage == nil { stage = BustStage() }
        link()
        if Demo.value("-open") == "posture-fit" { fitting = true }
        if Demo.value("-open") == "posture-rules" { pages = [.rules] }
        if Demo.value("-open") == "posture-drill" { drilling = true }
        if Demo.value("-open") == "posture-log" { pages = [.rules, .log] }
        if ["good", "bent", "warn", "turn", "denied"].contains(Demo.value("-posture") ?? ""), !service.active { service.start() }
    }

    private var page: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                figure
                PostureNow(fitted: fitted).frame(maxWidth: .infinity, minHeight: 88, alignment: .topLeading)
                controls.padding(.top, 16)
                if fitted || now.total > 0 {
                    day.padding(.top, 40)
                    week.padding(.top, 40)
                }
                drill.padding(.top, 34)
                more
                Text("Die AirPods messen nur, wie weit dein Kopf nach vorn kippt, nicht deinen Rücken. Sitzt du krumm und schaust trotzdem geradeaus, merken sie das nicht. Schaust du lange nach unten aufs Handy, zählt das als krumm. Im Liegen zählt nichts.")
                    .font(.footnote).foregroundStyle(Ink.soft).fixedSize(horizontal: false, vertical: true).padding(.top, 18)
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 36)
        }
        .scrollIndicators(.hidden)
        .modifier(DemoScroll())
        .background(.black)
    }

    /// Die Figur macht nach, was die AirPods messen. Nach dem Einmessen kommt auch das Licht von hier zurück.
    private func link() {
        service.onPose = { [stage] in stage?.pose($0, $1, $2, $0 == 0 && $1 == 0 && $2 == 0 ? 0.7 : 0.09) }
        stage?.light(service.look)
    }

    // MARK: Live

    private var figure: some View {
        ZStack {
            Color.clear
            if let stage { PostureBust(stage: stage, fitted: fitted).transition(.opacity) }
        }
        .frame(height: 330)
        .padding(.horizontal, -24)
        .animation(.easeOut(duration: 0.4), value: stage == nil)
    }

    @ViewBuilder private var controls: some View {
        if service.denied {
            Button("Einstellungen öffnen") { if let u = URL(string: UIApplication.openSettingsURLString) { openURL(u) } }.buttonStyle(SolidButton())
        } else if !fitted {
            Button("Einmessen") { fitting = true }.buttonStyle(SolidButton())
        } else {
            switch service.phase {
            case .off: Button("Starten") { service.start() }.buttonStyle(SolidButton())
            case .paused: HStack(spacing: 10) { Button("Weiter") { service.start() }.buttonStyle(SolidButton()); end }
            default: HStack(spacing: 10) { Button("Pause") { pausing = true }.buttonStyle(SolidButton(quiet: true)); end }
            }
        }
    }

    private var end: some View {
        Button { service.finish() } label: { Image(systemName: "stop.fill") }.buttonStyle(SolidButton(quiet: true)).frame(width: 84).accessibilityLabel("Beenden")
    }

    // MARK: Heute oder der angetippte Tag

    private var day: some View {
        let d = picked ?? store.today, x = d == store.today ? now : Posture.day(store.data, d)
        return VStack(alignment: .leading, spacing: 0) {
            Section_(title: d == store.today ? "Heute" : d == store.today - 1 ? "Gestern" : "\(d.longName), \(d.dayMonth)")
            if x.total < 60 {
                Text(d == store.today ? "Heute hast du noch nicht gemessen." : "An dem Tag hast du nicht gemessen.").foregroundStyle(Ink.soft).padding(.top, 6)
            } else {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text("\(x.percent)\(Num.gap)%").font(.tall(92)).lineLimit(1).contentTransition(.numericText()).padding(.leading, -2)
                    Text("gerade").font(.body.weight(.semibold))
                }
                .frame(height: 88)
                .padding(.top, 4)
                .accessibilityElement(children: .combine)
                HStack(alignment: .top, spacing: 0) {
                    Figures(value: Posture.short(x.total), label: "gemessen", size: 34).frame(maxWidth: .infinity, alignment: .leading)
                    Figures(value: Posture.short(x.best), label: "am Stück gerade", size: 34).frame(maxWidth: .infinity, alignment: .leading)
                    Figures(value: "\(x.warnings)", label: x.warnings == 1 ? "Warnung" : "Warnungen", size: 34).frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(.top, 8)
            }
        }
        .animation(.snappy, value: x)
    }

    private var week: some View {
        let w = Posture.week(store.data, until: store.today)
        let days = (0..<7).reversed().map { i -> PostureBars.Bar in
            let d = store.today - i
            return PostureBars.Bar(day: d, value: i == 0 ? now : Posture.day(store.data, d))
        }
        return VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Section_(title: "Letzte 7 Tage")
                if w.sum.total >= 60 { Text("\(w.sum.percent)\(Num.gap)%").font(.tall(34)).contentTransition(.numericText()) }
            }
            .accessibilityElement(children: .combine)
            if w.sum.total + now.total >= 60 {
                PostureBars(bars: days, picked: picked ?? store.today) { d in picked = d == store.today ? nil : d }.padding(.top, 14)
                Text("Hell ist gerade, dunkel ist krumm.").font(.footnote).foregroundStyle(Ink.soft).padding(.top, 12)
            }
            Text(Posture.effect(store.data, on: store.today)).fixedSize(horizontal: false, vertical: true).padding(.top, 12)
        }
    }

    // MARK: Übungen

    @ViewBuilder private var drill: some View {
        if Posture.advised(now) {
            VStack(alignment: .leading, spacing: 0) {
                Section_(title: "Drei Minuten dagegen")
                Text("Heute warst du schon \(Posture.time(now.bent)) krumm. Vier Übungen ohne Geräte holen dich raus.").foregroundStyle(Ink.soft).fixedSize(horizontal: false, vertical: true).padding(.top, 6)
                Button("Übungen starten") { drilling = true }.buttonStyle(SolidButton(quiet: true)).padding(.top, 16)
            }
            .padding(.bottom, 26)
        } else {
            VStack(spacing: 0) {
                Hairline()
                Button { drilling = true } label: {
                    line("Drei Minuten gegen das Krummsitzen", now.drill == true ? "Heute schon gemacht" : "Vier Übungen ohne Geräte, geht überall") {
                        if now.drill == true { Tick(done: true) } else { chevron }
                    }
                }
                .buttonStyle(RowButton())
            }
        }
    }

    private var more: some View {
        let r = service.rules
        return VStack(spacing: 0) {
            Hairline()
            if fitted {
                Button { pages = [.rules] } label: { line("Warnung", "\(r.strict.label), nach \(r.delay == 60 ? "einer Minute" : "\(r.delay) Sekunden")") { chevron } }.buttonStyle(RowButton())
                Hairline()
            }
            Button { pages = [.science] } label: { line("Was die Studien sagen", "Kräftigen, Dehnen und Warnungen im Ohr") { chevron } }.buttonStyle(RowButton())
            Hairline()
        }
    }

    private var chevron: some View { Image(systemName: "chevron.right").font(.system(size: 14, weight: .semibold)).foregroundStyle(Ink.faint) }

    private func line(_ title: String, _ detail: String, @ViewBuilder _ mark: () -> some View) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.body.weight(.semibold))
                Text(detail).font(.subheadline).foregroundStyle(Ink.soft)
            }
            .multilineTextAlignment(.leading)
            Spacer(minLength: 12)
            mark()
        }
        .frame(minHeight: 72)
    }
}

private struct PostureBust: View {
    let stage: BustStage
    var fitted: Bool
    private let service = PostureService.shared

    var body: some View { BustView(stage: stage, look: service.look, limit: fitted ? service.limit : nil) }
}

/// Was gerade gemessen wird. Eigene Ansicht, damit sich bei jeder Kopfbewegung nur diese Zeilen ändern und nicht die ganze Seite.
private struct PostureNow: View {
    var fitted: Bool
    private let service = PostureService.shared

    var body: some View {
        if service.denied {
            words("Bewegung ist nicht erlaubt", "Schalte in den iPhone-Einstellungen unter Ascend „Bewegung & Fitness“ ein, dann kann Ascend die AirPods lesen.")
        } else if service.active, service.held {
            words("Pause", "Solange du trainierst, wird nicht gemessen. Danach geht es von allein weiter.")
        } else {
            switch service.phase {
            case .off:
                if fitted, service.always, service.skipped == Day.today {
                    words("Für heute aus", "Morgen misst Ascend wieder von allein.")
                } else if fitted {
                    words("Bereit", "Steck die AirPods ein und setz dich hin. Du kannst das iPhone danach sperren.")
                } else {
                    words("Wie gerade sitzt du?", "Deine AirPods merken, wenn dein Kopf nach vorn kippt, und warnen dich im Ohr. Miss dich einmal ein, das dauert 20 Sekunden.")
                }
            case .waiting where service.always: words("Bereit", "Sobald deine AirPods drin sind, misst Ascend von allein. Auch wenn du es zumachst.")
            case .waiting: words("Wartet auf die AirPods", "Steck beide ein. Sie müssen mit diesem iPhone verbunden sein.")
            case let .paused(until): rest(until)
            case .on where service.flat: words("Im Liegen", "Dann sagt die Kopfneigung nichts über deine Haltung. Sobald du sitzt, geht es weiter.")
            case .on:
                switch service.state {
                case .good: words("Gerade", "\(max(0, service.angle))° nach vorn\(service.streak < 60 ? "" : ", seit \(Posture.time(service.streak))")")
                case .bent: words("Krumm", "\(service.angle)° nach vorn, Warnung in \(service.left) \(service.left == 1 ? "Sekunde" : "Sekunden")")
                case .warned: alarm
                }
            }
        }
    }

    private func head(_ t: String) -> some View { Text(t).font(.title.weight(.bold)).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader) }

    private func words(_ title: String, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            head(title)
            Text(text).foregroundStyle(Ink.soft).monospacedDigit().fixedSize(horizontal: false, vertical: true)
        }
    }

    private func rest(_ until: Date) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            head("Pause")
            HStack(spacing: 0) {
                Text("Weiter in ")
                Text(timerInterval: Date.now...max(.now, until), countsDown: true).monospacedDigit()
            }
            .foregroundStyle(Ink.soft)
        }
    }

    /// Eine Warnung ist weiß
    private var alarm: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text("Kopf hoch").font(.title.weight(.bold))
            Text("\(service.angle)° nach vorn. Schultern zurück.").monospacedDigit().fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(.black)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 18)
        .padding(.vertical, 13)
        .background(.white, in: .rect(cornerRadius: 26))
        .accessibilityElement(children: .combine)
    }
}

/// Sieben Säulen: je höher, desto länger gemessen. Antippen zeigt oben den Tag.
private struct PostureBars: View {
    struct Bar: Identifiable {
        var day: Day
        var value: PostureDay
        var id: Int { day.index }
    }

    var bars: [Bar]
    var picked: Day
    var tap: (Day) -> Void
    private static let high = 104.0

    var body: some View {
        // Mindestens eine Stunde hoch, sonst sähen fünf Minuten nach viel aus
        let top = max(3600, bars.map(\.value.total).max() ?? 0)
        HStack(alignment: .bottom, spacing: 8) {
            ForEach(bars) { b in
                Button { tap(b.day) } label: { column(b, top) }.buttonStyle(RowButton())
            }
        }
        .sensoryFeedback(.selection, trigger: picked)
        .animation(.snappy, value: picked)
    }

    private func column(_ b: Bar, _ top: Double) -> some View {
        let on = b.day == picked, v = b.value
        return VStack(spacing: 8) {
            VStack(spacing: 2) {
                Spacer(minLength: 0)
                if v.total < 60 {
                    Capsule().fill(Ink.faint).frame(width: 12, height: 2)
                } else {
                    if v.bent > 0 { RoundedRectangle(cornerRadius: 5).fill(.white.opacity(0.26)).frame(height: max(3, Self.high * v.bent / top)) }
                    if v.good > 0 { RoundedRectangle(cornerRadius: 5).fill(.white).frame(height: max(3, Self.high * v.good / top)) }
                }
            }
            .frame(height: Self.high + 8)
            .opacity(on ? 1 : 0.62)
            Text(b.day.shortName).font(.footnote.weight(on ? .bold : .regular)).foregroundStyle(on ? .white : Ink.soft).dynamicTypeSize(...DynamicTypeSize.xxLarge)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(b.day.longName)
        .accessibilityValue(v.total < 60 ? "nicht gemessen" : "\(v.percent) Prozent gerade in \(Posture.time(v.total))")
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

// MARK: Übungen

/// Dieselbe Führung wie beim Aufwärmen, nur mit den Übungen für die Haltung
struct DrillView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        WarmupView(steps: Posture.drill, title: "Für deine Haltung", skip: nil, close: { dismiss() }) { _ in
            store.drilled()
            dismiss()
        }
        .background(.black)
        .onAppear { PostureService.shared.hold(true); UIApplication.shared.isIdleTimerDisabled = true }
        .onDisappear { PostureService.shared.hold(false); UIApplication.shared.isIdleTimerDisabled = false }
    }
}

// MARK: Warnung einstellen

struct PostureRulesView: View {
    @Environment(AppStore.self) private var store
    var refit: () -> Void
    var log: () -> Void
    private let service = PostureService.shared

    var body: some View {
        let r = service.rules
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Toggle(isOn: Binding(get: { r.always != false }, set: { v in change { $0.always = v ? nil : false } })) {
                    two("Immer messen", "Startet von allein, sobald deine AirPods drin sind. Braucht etwas mehr Akku.")
                }
                .frame(minHeight: 84)
                Hairline()
                Section_(title: "Wie streng").padding(.top, 30)
                Segments(options: PostureRules.Strict.allCases, selected: r.strict, name: { $0.label }) { v in change { $0.strict = v } }.padding(.top, 12)
                Text("Gewarnt wirst du ab \(Int(service.limit.rounded()))° nach vorn.").font(.subheadline).foregroundStyle(Ink.soft).padding(.top, 12)
                Hairline().padding(.top, 20)
                HStack {
                    Text("Warnen nach").font(.body.weight(.semibold))
                    Spacer(minLength: 12)
                    Picker("Warnen nach", selection: Binding(get: { r.delay }, set: { v in change { $0.delay = v } })) {
                        ForEach(PostureRules.delays, id: \.self) { Text($0 == 60 ? "1 Minute" : "\($0) Sekunden").tag($0) }
                    }
                    .labelsHidden()
                    .tint(.white)
                }
                .frame(minHeight: 60)
                Hairline()
                Section_(title: "So meldet es sich").padding(.top, 34).padding(.bottom, 4)
                toggle("Ton im Ohr", "Deine Musik läuft weiter", \.sound)
                Hairline()
                toggle("Vibration", "Auch in der Hosentasche", \.buzz)
                Hairline()
                toggle("Mitteilung", "Wenn du gerade etwas anderes offen hast", \.notice)
                Hairline()
                toggle("Ton beim Aufrichten", "Kurz und freundlich", \.praise)
                Hairline()
                Button("Ton anhören") { service.tone.sample() }.buttonStyle(SolidButton(quiet: true)).padding(.top, 24)
                ProbeButton().padding(.top, 10)
                Button("Neu einmessen", action: refit).buttonStyle(SolidButton(quiet: true)).padding(.top, 10)
                Text("Bleibst du krumm, meldet es sich nach 30 Sekunden nochmal, danach immer seltener.")
                    .font(.footnote).foregroundStyle(Ink.soft).fixedSize(horizontal: false, vertical: true).padding(.top, 20)
                Text("Die Messung läuft weiter, wenn du das iPhone sperrst oder andere Apps nutzt. Nach einem Neustart vom iPhone, oder wenn du Ascend aus der App-Übersicht wegwischst, öffne es einmal kurz. Sitzt du gerade und die Figur nicht, miss dich neu ein.")
                    .font(.footnote).foregroundStyle(Ink.soft).fixedSize(horizontal: false, vertical: true).padding(.top, 10)
                Hairline().padding(.top, 24)
                Button(action: log) {
                    HStack {
                        two("Protokoll", "Falls es im Hintergrund einmal nicht misst")
                        Spacer(minLength: 12)
                        Image(systemName: "chevron.right").font(.system(size: 14, weight: .semibold)).foregroundStyle(Ink.faint)
                    }
                    .frame(minHeight: 72)
                }
                .buttonStyle(RowButton())
                Hairline()
            }
            .tint(Ink.gain)
            .padding(.horizontal, 24)
            .padding(.bottom, 36)
        }
        .scrollIndicators(.hidden)
        .background(.black)
        .navigationTitle("Warnung")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func change(_ set: (inout PostureRules) -> Void) {
        var r = service.rules
        set(&r)
        store.setPosture(r)
    }

    private func toggle(_ title: String, _ note: String, _ k: WritableKeyPath<PostureRules, Bool>) -> some View {
        Toggle(isOn: Binding(get: { service.rules[keyPath: k] }, set: { v in change { $0[keyPath: k] = v } })) { two(title, note) }.frame(minHeight: 72)
    }

    private func two(_ title: String, _ note: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(title).font(.body.weight(.semibold))
            Text(note).font(.subheadline).foregroundStyle(Ink.soft)
        }
        .multilineTextAlignment(.leading)
        .fixedSize(horizontal: false, vertical: true)
    }
}

/// Schickt in ein paar Sekunden eine Mitteilung. So siehst du gleich, ob sie auch bei gesperrtem iPhone und „Nicht stören“ ankommt.
struct ProbeButton: View {
    @State private var left = 0
    @State private var blocked = false
    @Environment(\.openURL) private var openURL

    var body: some View {
        Button(left > 0 ? "Sperr jetzt dein iPhone, \(left)" : "Mitteilung testen", action: run)
            .buttonStyle(SolidButton(quiet: true))
            .contentTransition(.numericText(countsDown: true))
            .animation(.snappy, value: left)
            .task(id: left) {
                guard left > 0 else { return }
                try? await Task.sleep(for: .seconds(1))
                if !Task.isCancelled { left -= 1 }
            }
            .alert("Mitteilungen sind aus", isPresented: $blocked) {
                Button("Einstellungen öffnen") { if let u = URL(string: UIApplication.openNotificationSettingsURLString) { openURL(u) } }
                Button("Abbrechen", role: .cancel) {}
            } message: {
                Text("Erlaub sie für Ascend, sonst kommt nichts an.")
            }
    }

    private func run() {
        guard left == 0 else { return }
        Task {
            guard await Notifier.allow() else { blocked = true; return }
            Notifier.test(after: 8)
            left = 8
        }
    }
}

/// Was beim Messen passiert ist, das Neueste oben. Zum Verschicken, wenn etwas hakt.
struct PostureLogView: View {
    private let log = PostureLog.shared

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                if log.lines.isEmpty {
                    Text("Noch nichts passiert. Sobald gemessen wird, steht hier, wann Werte ankamen und ob der Ton lief.")
                        .foregroundStyle(Ink.soft).fixedSize(horizontal: false, vertical: true).padding(.vertical, 14)
                }
                ForEach(Array(log.lines.enumerated().reversed()), id: \.offset) { _, t in
                    Text(t).font(.footnote).monospacedDigit().fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 9)
                    Hairline()
                }
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 36)
        }
        .background(.black)
        .navigationTitle("Protokoll")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .primaryAction) { ShareLink(item: log.text) { Image(systemName: "square.and.arrow.up") }.accessibilityLabel("Protokoll teilen").disabled(log.lines.isEmpty) } }
    }
}
