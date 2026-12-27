import SwiftUI

// MARK: Malen

extension Drawing.Tint {
    var color: Color {
        switch self {
        case .white: return .white
        case .black: return .black
        case .core: return Ink.core
        case .gain: return Ink.gain
        case .glow: return Ink.glow
        case .ember: return Ink.ember
        case .dusk: return Ink.dusk
        case .deep: return Ink.deep
        }
    }
}

extension GraphicsContext {
    /// Malt eine fertige Zeichnung, Schritt für Schritt
    func paint(_ d: Drawing) {
        for s in d.steps {
            switch s {
            case let .area(p, f): fill(Self.line(p, closed: true), with: Self.shade(f))
            case let .line(p, f, w): stroke(Self.line(p), with: Self.shade(f), style: StrokeStyle(lineWidth: w, lineCap: .round, lineJoin: .round))
            case let .ball(at, r, f): fill(Self.disc(at, r), with: Self.shade(f))
            case let .ring(at, r, f, w): stroke(Self.disc(at, r), with: Self.shade(f), lineWidth: w)
            case let .light(at, r, wide, high, stops, area):
                var g = self
                g.blendMode = .plusLighter
                g.translateBy(x: at.x, y: at.y)
                g.scaleBy(x: wide, y: high)
                let all = Path(CGRect(x: -r, y: -r, width: 2 * r, height: 2 * r))
                let spot = area.map { Self.line($0.map { Pt(x: ($0.x - at.x) / wide, y: ($0.y - at.y) / high) }, closed: true) } ?? all
                g.fill(spot, with: .radialGradient(Self.gradient(stops), center: .zero, startRadius: 0, endRadius: r))
            }
        }
    }

    static func line(_ p: [Pt], closed: Bool = false) -> Path {
        Path { path in
            path.addLines(p.map { CGPoint(x: $0.x, y: $0.y) })
            if closed { path.closeSubpath() }
        }
    }

    private static func disc(_ at: Pt, _ r: Double) -> Path { Path(ellipseIn: CGRect(x: at.x - r, y: at.y - r, width: 2 * r, height: 2 * r)) }

    private static func gradient(_ s: [Drawing.Stop]) -> Gradient { Gradient(stops: s.map { .init(color: $0.tint.color.opacity($0.alpha), location: $0.at) }) }

    private static func shade(_ f: Drawing.Fill) -> Shading {
        switch f {
        case let .flat(t, a): return .color(t.color.opacity(a))
        case let .fade(s, a, b): return .linearGradient(gradient(s), startPoint: CGPoint(x: a.x, y: a.y), endPoint: CGPoint(x: b.x, y: b.y))
        case let .round(s, c, r): return .radialGradient(gradient(s), center: CGPoint(x: c.x, y: c.y), startRadius: 0, endRadius: r)
        }
    }
}

/// Die Berge mit deinem Punkt darauf
struct PanoramaView: View, Animatable {
    var scene: Panorama
    /// So weit bist du auf dem Weg nach oben, 0…1
    var share: Double
    /// Kurzes Aufleuchten
    var flare = 0.0

    var animatableData: AnimatablePair<Double, Double> {
        get { AnimatablePair(share, flare) }
        set { (share, flare) = (newValue.first, newValue.second) }
    }

    var body: some View {
        let dot = scene.dot(share)
        Canvas(opaque: true) { c, size in
            let all = Path(CGRect(origin: .zero, size: size))
            c.fill(all, with: .color(.black))
            c.paint(scene.drawing(share, flare: flare))
            Grain.lay(c, all, 0.05)
        }
        .overlay { Halo(still: false).position(x: dot.x, y: dot.y) }
        .accessibilityHidden(true)
    }
}

// MARK: Startseite

/// Einstieg auf Home. Er steht unten rechts im Berg, denn dort kommt der Punkt bis zum Zieltag nie vorbei.
struct LevelSpot: View {
    @Environment(AppStore.self) private var store

    var body: some View {
        let c = Climb(store.data, today: store.today)
        Button { Way.shared.open = .level } label: {
            HStack(spacing: 10) {
                VStack(alignment: .trailing, spacing: 1) {
                    Text("Level \(c.leg.number)").font(.body.weight(.semibold))
                    Text("noch \(Climb.text(c.left))").font(.subheadline).foregroundStyle(Ink.soft).contentTransition(.numericText(countsDown: true)).animation(.snappy, value: c.left)
                }
                Image(systemName: "chevron.right").font(.system(size: 14, weight: .semibold)).foregroundStyle(Ink.faint)
            }
            .lineLimit(1)
            .frame(minHeight: 48)
        }
        .buttonStyle(RowButton())
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel(c.line + " bis \(c.leg.toward)")
        .accessibilityHint("Zeigt Höhenmeter, Serien, Kraft und Abzeichen")
    }
}

// MARK: Seite

/// Höhenmeter, Serien, Kraft und Abzeichen
struct LevelView: View {
    private enum Page: Hashable { case peaks }

    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var calm
    /// Der Punkt ist losgelaufen
    @State private var up = false
    @State private var medal: Medal?
    @State private var pages: [Page] = []

    var body: some View {
        let level = Level(store.data, today: store.today)
        NavigationStack(path: $pages) {
            page(level)
                .navigationTitle("Level \(level.climb.leg.number)")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Fertig") { dismiss() } } }
                .navigationDestination(for: Page.self) { _ in PeaksPage(climb: level.climb) }
        }
        .sheet(item: $medal) { MedalSheet(medal: $0) }
        .sensoryFeedback(.selection, trigger: medal?.id)
    }

    private func page(_ level: Level) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                hero(level.climb)
                VStack(alignment: .leading, spacing: 0) {
                    goal(level.climb)
                    peaks(level.climb).padding(.top, 22)
                    StreakRow(title: "Tage am Stück", streak: level.days, text: level.days.dayText(today: store.today))
                    Hairline()
                    StreakRow(title: "Wochen am Stück", streak: level.weeks, text: level.weeks.weekText)
                    Hairline()
                    PowerPart(power: level.power).padding(.top, 38)
                    MedalPart(level: level) { medal = $0 }.padding(.top, 44)
                    rules.padding(.top, 40)
                }
                .padding(.horizontal, 24)
            }
            .padding(.bottom, 36)
        }
        .scrollIndicators(.hidden)
        .modifier(DemoScroll())
        .background(.black)
    }

    private func hero(_ c: Climb) -> some View {
        GeometryReader { g in
            Hero(scene: Panorama(level: c.leg.number, width: g.size.width, height: Hero.high + Hero.over, top: Hero.over + 98), leg: c.leg, share: up ? c.share : 0)
                .animation(calm ? nil : .easeInOut(duration: 1.6), value: up)
                .offset(y: -Hero.over)
        }
        .frame(height: Hero.high)
        .onAppear { up = true }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(c.meters) Höhenmeter. Der nächste Berg ist \(c.leg.name), \(Climb.text(c.leg.peak.height)) hoch.")
    }

    private func goal(_ c: Climb) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(c.goal).font(.title3.weight(.semibold))
            Text(c.hint(store.data, today: store.today)).font(.subheadline).foregroundStyle(Ink.soft)
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private func peaks(_ c: Climb) -> some View {
        VStack(spacing: 0) {
            Hairline()
            Button { pages = [.peaks] } label: {
                HStack(spacing: 10) {
                    Text("Alle Berge").font(.body.weight(.semibold)).frame(maxWidth: .infinity, alignment: .leading)
                    Text("\(c.leg.index) von \(Peak.all.count)").font(.subheadline).foregroundStyle(Ink.soft)
                    Image(systemName: "chevron.right").font(.system(size: 14, weight: .semibold)).foregroundStyle(Ink.faint)
                }
                .frame(minHeight: 56)
            }
            .buttonStyle(RowButton())
            Hairline()
        }
    }

    private var rules: some View {
        VStack(alignment: .leading, spacing: 7) {
            Section_(title: "So sammelst du").padding(.bottom, 3)
            ForEach(Level.rules, id: \.self) { Text($0).font(.subheadline).foregroundStyle(Ink.soft).fixedSize(horizontal: false, vertical: true) }
        }
    }
}

/// Oben auf der Seite: die Zahl, die Berge und der Name am Gipfel. Beim Öffnen läuft der Punkt hoch und die Zahl zählt mit.
private struct Hero: View, Animatable {
    var scene: Panorama
    var leg: Leg
    var share: Double

    static let high = 326.0
    /// So weit reicht der Himmel noch hinter die Leiste oben
    static let over = 130.0

    var animatableData: Double {
        get { share }
        set { share = newValue }
    }

    var body: some View {
        let meters = leg.from + Int((Double(leg.to - leg.from) * share).rounded())
        ZStack(alignment: .topLeading) {
            PanoramaView(scene: scene, share: share)
            VStack(alignment: .leading, spacing: 0) {
                Text(Climb.digits(meters)).font(.tall(112)).tracking(-1).lineLimit(1).padding(.leading, -4).frame(height: 98)
                Text("Höhenmeter").font(.body.weight(.semibold)).padding(.top, 2)
            }
            .padding(.top, Self.over)
            .padding(.leading, 24)
            VStack(spacing: 1) {
                Text(leg.peak.name).font(.subheadline.weight(.semibold))
                Text(leg.detail).font(.footnote).foregroundStyle(.white.opacity(0.78))
            }
            .lineLimit(1)
            .fixedSize()
            .frame(width: 180, height: 50, alignment: .bottom)
            .position(x: min(scene.summit.x, scene.width - 90), y: scene.roof - 30)
        }
        // Die Berge wachsen nicht mit, deshalb hat die Schrift hier eine Obergrenze
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .frame(width: scene.width, height: scene.height)
    }
}

// MARK: Serien

/// Wie viele am Stück, daneben die letzten als Striche: hell geschafft, matt überbrückt, dunkel offen
private struct StreakRow: View {
    var title: String
    var streak: Streak
    var text: String
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .lastTextBaseline, spacing: 12) {
                Text(title).font(.body.weight(.semibold))
                Spacer(minLength: 0)
                // Ohne laufende Serie steht keine Null da
                if streak.now == 0 { marks }
            }
            if streak.now > 0 { figures.padding(.top, 8) }
            Text(text).font(.subheadline).foregroundStyle(Ink.soft).fixedSize(horizontal: false, vertical: true).padding(.top, streak.now == 0 ? 5 : 9)
        }
        .padding(.top, 20)
        .padding(.bottom, 22)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
    }

    private var figures: some View {
        // Bei sehr großer Schrift stehen die Striche darunter
        let line = type.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10)) : AnyLayout(HStackLayout(alignment: .lastTextBaseline, spacing: 12))
        return line {
            HStack(alignment: .lastTextBaseline, spacing: 9) {
                Text("\(streak.now)").font(.tall(64)).lineLimit(1).fixedSize().contentTransition(.numericText()).padding(.leading, -2).frame(height: 58)
                Text(streak.record).font(.subheadline).foregroundStyle(Ink.soft).fixedSize(horizontal: false, vertical: true)
            }
            if !type.isAccessibilitySize { Spacer(minLength: 0) }
            marks
        }
    }

    private var marks: some View {
        HStack(alignment: .bottom, spacing: 7) {
            ForEach(streak.marks.indices, id: \.self) { i in
                let m = streak.marks[i]
                Capsule().fill(Color.white.opacity(m == .done ? 1 : m == .spared ? 0.48 : 0.2)).frame(width: 3, height: 24)
            }
        }
    }

    private var spoken: String {
        let count = streak.now > 0 ? "\(streak.now) \(title)" : title
        return [count, streak.now > 0 ? streak.record : "", text].filter { !$0.isEmpty }.joined(separator: ", ")
    }
}

// MARK: Kraft

/// Dein Rang, wie weit es bis zum nächsten ist und die drei größten Sprünge
private struct PowerPart: View {
    var power: Power

    private var grown: Bool { power.gain >= 0.5 }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                Section_(title: "Kraft")
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    Text(power.rank.label).font(.largeTitle.weight(.bold)).lineLimit(1).minimumScaleFactor(0.7)
                    Spacer(minLength: 0)
                    if grown { Text(Num.change(power.gain)).font(.tall(34)).foregroundStyle(Ink.gain).fixedSize() }
                }
                .padding(.top, 6)
                Ruler(value: power.share, color: grown ? Ink.gain : .white).padding(.top, 8)
                HStack {
                    Text(power.marks.low)
                    Spacer()
                    Text(power.marks.high)
                }
                .font(.footnote).foregroundStyle(Ink.soft).padding(.top, 8)
                Text(power.text).font(.subheadline).foregroundStyle(Ink.soft).fixedSize(horizontal: false, vertical: true).padding(.top, 14)
            }
            .accessibilityElement(children: .combine)
            VStack(spacing: 0) {
                ForEach(power.jumps.prefix(3)) { j in
                    Hairline()
                    ReportRow(line: ReportLine(tone: .better, text: j.name, value: Num.change(j.percent)))
                }
            }
            .padding(.top, 14)
        }
    }
}

// MARK: Abzeichen

/// Eine runde Münze. Geschafft ist sie weiß, sonst zeigt der Rand, wie weit du bist.
struct Coin: View {
    var medal: Medal
    var size: CGFloat = 36
    /// Nur bei der nächsten zeigt der Rand den Stand. Bei allen wäre es zu unruhig.
    var live = true

    private var thick: CGFloat { max(1.6, size * 0.028) }

    var body: some View {
        ZStack {
            if medal.done {
                Circle().fill(.white)
            } else {
                Circle().strokeBorder(Color.white.opacity(0.2), lineWidth: thick)
                if live, medal.share > 0 {
                    Circle().trim(from: 0, to: medal.share).stroke(Color.white.opacity(0.92), style: StrokeStyle(lineWidth: thick, lineCap: .round))
                        .rotationEffect(.degrees(-90)).padding(thick / 2)
                }
            }
            Text(medal.face).font(.tall(size * (medal.face.count > 2 ? 0.42 : 0.5), .semibold)).lineLimit(1).minimumScaleFactor(0.6).padding(.horizontal, size * 0.08)
                .foregroundStyle(medal.done ? Color.black : Color.white.opacity(live ? 0.72 : 0.4))
        }
        .frame(width: size, height: size)
        // Die Ziffer gehört zur Münze und wächst nicht heraus
        .dynamicTypeSize(.large)
    }
}

/// Je Thema eine Reihe. So wandern die weißen Münzen mit der Zeit nach rechts.
private struct MedalPart: View {
    var level: Level
    var tap: (Medal) -> Void
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Section_(title: "Abzeichen")
                Text("\(level.won)").font(.tall(34)).contentTransition(.numericText())
                Text("von \(level.medals.count)").font(.subheadline).foregroundStyle(Ink.soft)
            }
            .accessibilityElement(children: .combine)
            .padding(.bottom, 8)
            ForEach(Medal.Kind.allCases) { row($0) }
        }
    }

    private func row(_ kind: Medal.Kind) -> some View {
        let list = level.medals.filter { $0.kind == kind }, next = list.first { !$0.done }
        let line = type.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4)) : AnyLayout(HStackLayout(spacing: 6))
        return line {
            VStack(alignment: .leading, spacing: 1) {
                Text(kind.label).font(.subheadline.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.8)
                Text(state(kind, list, next)).font(.footnote).foregroundStyle(Ink.soft).lineLimit(1).minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityHidden(true)
            HStack(spacing: 0) {
                ForEach(list) { m in coin(m, live: kind == .once || m == next) }
                // Fünf Spalten, damit die ersten Münzen alle untereinander stehen
                ForEach(list.count..<max(5, list.count), id: \.self) { _ in Color.clear.frame(width: 44, height: 1) }
            }
        }
        .frame(minHeight: 60)
    }

    private func state(_ kind: Medal.Kind, _ list: [Medal], _ next: Medal?) -> String {
        guard let next else { return "alle geschafft" }
        return kind == .once ? "\(list.filter(\.done).count) von \(list.count)" : next.state
    }

    private func coin(_ m: Medal, live: Bool) -> some View {
        Button { tap(m) } label: { Coin(medal: m, live: live).frame(width: 44, height: 52).contentShape(.rect) }
            .buttonStyle(RowButton())
            .accessibilityLabel(m.title)
            .accessibilityValue(m.day.map { "geschafft am \($0.dayMonth)" } ?? m.state)
    }
}

/// Eine Münze ganz groß, mit dem Tag oder dem, was noch fehlt
private struct MedalSheet: View {
    var medal: Medal
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                GlowCoin(medal: medal).padding(.top, 52)
                Text(medal.title).font(.title.weight(.bold)).lineLimit(type.isAccessibilitySize ? nil : 2).minimumScaleFactor(0.7).padding(.top, 30).accessibilityAddTraits(.isHeader)
                Text(medal.done ? medal.text : medal.open).foregroundStyle(Ink.soft).padding(.top, 6)
                Text(medal.day.map { "Geschafft am \($0.full)" } ?? medal.state).font(.subheadline.weight(.semibold)).padding(.top, 18)
            }
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 32)
            .padding(.bottom, 28)
        }
        .scrollIndicators(.hidden)
        .scrollBounceBehavior(.basedOnSize)
        .presentationDetents([.height(410), .large])
        .presentationDragIndicator(.visible)
    }
}

/// Große Münze. Ist sie geschafft, steht das erste Licht dahinter.
struct GlowCoin: View {
    var medal: Medal
    /// 0…1, geht mit dem Licht an
    var light = 1.0

    private static let sky = Gradient(stops: [
        .init(color: Ink.core.opacity(0.9), location: 0), .init(color: Ink.gain.opacity(0.75), location: 0.42), .init(color: Ink.glow.opacity(0.42), location: 0.54),
        .init(color: Ink.ember.opacity(0.2), location: 0.72), .init(color: Ink.dusk.opacity(0), location: 1),
    ])

    var body: some View {
        Coin(medal: medal, size: 132)
            .background {
                if medal.done {
                    Circle().fill(RadialGradient(gradient: Self.sky, center: .center, startRadius: 0, endRadius: 150))
                        .frame(width: 300, height: 300).opacity(light).allowsHitTesting(false)
                }
            }
            .accessibilityHidden(true)
    }
}

// MARK: Alle Berge

/// Alle Berge der Reihe nach. Geschaffte sind weiß, der nächste füllt sich von unten.
private struct PeaksPage: View {
    var climb: Climb
    @Environment(AppStore.self) private var store
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        let first = climb.leg.number - climb.leg.index
        ScrollView {
            VStack(spacing: 0) {
                ForEach((0..<Peak.all.count).map { Leg(first + $0) }) { leg in
                    row(leg)
                    Hairline()
                }
            }
            .padding(.horizontal, 24)
            .padding(.top, 4)
            .padding(.bottom, 36)
        }
        .scrollIndicators(.hidden)
        .modifier(DemoScroll())
        .background(.black)
        .navigationTitle(climb.leg.round > 1 ? "Berge, \(climb.leg.round). Runde" : "Alle Berge")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func row(_ leg: Leg) -> some View {
        let day = climb.summits.first { $0.leg == leg }?.day, here = leg == climb.leg
        return HStack(spacing: 16) {
            PeakIcon(index: leg.index, share: day != nil ? 1 : here ? climb.share : 0, near: here)
            VStack(alignment: .leading, spacing: 2) {
                Text(leg.peak.name).font(.body.weight(.semibold)).foregroundStyle(day != nil || here ? .white : Ink.soft)
                Text(Climb.text(leg.peak.height)).font(.subheadline).foregroundStyle(day != nil || here ? Ink.soft : Ink.faint)
            }
            Spacer(minLength: 8)
            if let day { Text(day.ymd.y == store.today.ymd.y ? day.dayMonth : day.full).font(.subheadline).foregroundStyle(Ink.soft) }
            if here { Text("noch \(Climb.text(climb.left))").font(.subheadline.weight(.semibold)) }
        }
        .lineLimit(type.isAccessibilitySize ? 3 : 1)
        .minimumScaleFactor(0.8)
        .frame(minHeight: 72)
        .accessibilityElement(children: .combine)
    }
}

/// Der Umriss eines Bergs, bis zu deiner Höhe weiß gefüllt. An den Seiten läuft er aus, sonst sähe er abgeschnitten aus.
private struct PeakIcon: View {
    var index: Int
    var share: Double
    var near: Bool

    var body: some View {
        Canvas { c, size in
            let ridge = Outline.small(index, width: size.width, height: size.height - 1)
            guard let a = ridge.first, let b = ridge.last else { return }
            func white(_ alpha: Double) -> GraphicsContext.Shading {
                let stops: [Gradient.Stop] = [
                    .init(color: .white.opacity(0), location: 0), .init(color: .white.opacity(alpha), location: 0.3), .init(color: .white.opacity(alpha), location: 0.74), .init(color: .white.opacity(0), location: 1),
                ]
                return .linearGradient(Gradient(stops: stops), startPoint: .zero, endPoint: CGPoint(x: size.width, y: 0))
            }
            if share > 0 {
                var f = c
                f.clip(to: Path(CGRect(x: 0, y: size.height * (1 - share), width: size.width, height: size.height * share)))
                f.fill(GraphicsContext.line(ridge + [Pt(x: b.x, y: size.height), Pt(x: a.x, y: size.height)], closed: true), with: white(1))
            }
            c.stroke(GraphicsContext.line(ridge), with: white(share >= 1 ? 1 : near ? 0.75 : 0.36), style: StrokeStyle(lineWidth: 1.2, lineCap: .round, lineJoin: .round))
        }
        .frame(width: 64, height: 36)
        .accessibilityHidden(true)
    }
}
