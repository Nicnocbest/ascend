import SwiftUI

/// Schwarz, Weiß und erstes Licht. Das Licht gehört nur dem, was gewachsen ist.
enum Ink {
    static let soft = Color.white.opacity(0.62)
    static let faint = Color.white.opacity(0.34)
    static let line = Color.white.opacity(0.16)
    static let fill = Color.white.opacity(0.11)
    static let gain = Color(red: 254 / 255, green: 195 / 255, blue: 148 / 255)
    /// Fast weißer Kern des Lichts
    static let core = Color(red: 255 / 255, green: 236 / 255, blue: 220 / 255)
    // Der Himmel dahinter, von hell nach dunkel
    static let glow = Color(red: 250 / 255, green: 160 / 255, blue: 104 / 255)
    static let ember = Color(red: 226 / 255, green: 104 / 255, blue: 66 / 255)
    static let dusk = Color(red: 118 / 255, green: 48 / 255, blue: 66 / 255)
    static let deep = Color(red: 46 / 255, green: 26 / 255, blue: 58 / 255)
}

extension Font {
    /// Hohe, schmale Ziffern wie auf einem Maßband
    static func tall(_ size: CGFloat, _ weight: Font.Weight = .medium) -> Font {
        .system(size: size, weight: weight).width(.compressed).monospacedDigit()
    }
}

struct SolidButton: ButtonStyle {
    var quiet = false
    @Environment(\.isEnabled) private var on

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.body.weight(.semibold))
            .foregroundStyle(quiet ? Color.white : Color.black)
            .frame(maxWidth: .infinity, minHeight: 56)
            .modifier(Pill(solid: !quiet))
            .contentShape(.capsule)
            .opacity(on ? 1 : 0.35)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.snappy(duration: 0.18), value: configuration.isPressed)
    }
}

extension EnvironmentValues {
    /// Steht die Ansicht auf einem Blatt aus Glas? Dann wäre Glas darauf unsichtbar.
    @Entry var onGlass: Bool = false
}

/// Weiß für das Wichtige, Glas für den Rest
struct Pill: ViewModifier {
    var solid = false
    @Environment(\.onGlass) private var flat

    func body(content: Content) -> some View {
        if solid {
            content.background(.white, in: .capsule)
        } else if flat {
            content.background(Ink.fill, in: .capsule)
        } else {
            content.glassEffect(.regular.interactive(), in: .capsule)
        }
    }
}

/// Rinne für eine Auswahl: Glas auf schwarz, helle Fläche auf einem Blatt
private struct Groove: ViewModifier {
    var flat: Bool
    func body(content: Content) -> some View {
        if flat { content.background(Ink.fill, in: .capsule) } else { content.glassEffect(.regular, in: .capsule) }
    }
}

/// Kleiner Knopf aus Glas neben einer Überschrift
struct GlassLabel: View {
    var text: String
    var icon: String
    var body: some View {
        Label(text, systemImage: icon).font(.subheadline.weight(.semibold)).padding(.horizontal, 16).frame(minHeight: 44)
            .glassEffect(.regular.interactive(), in: .capsule).contentShape(.capsule)
    }
}

/// Runder Knopf aus Glas, nur mit Zeichen
struct GlassIcon: View {
    var name: String
    var size: CGFloat = 17
    var body: some View {
        Image(systemName: name).font(.system(size: size, weight: .semibold)).frame(width: 44, height: 44)
            .glassEffect(.regular.interactive(), in: .circle).contentShape(.circle)
    }
}

/// Zeile, die beim Antippen kurz aufhellt
struct RowButton: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .contentShape(.rect)
            .opacity(configuration.isPressed ? 0.55 : 1)
    }
}

struct Hairline: View {
    var inset: CGFloat = 0
    var body: some View {
        Rectangle().fill(Ink.line).frame(height: 0.75).padding(.leading, inset)
    }
}

/// Große Zahl mit kleiner Erklärung darunter
struct Figures: View {
    var value: String
    var label: String
    var size: CGFloat = 42
    var color: Color = .white

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value).font(.tall(size)).foregroundStyle(color).lineLimit(1).minimumScaleFactor(0.6)
            Text(label).font(.footnote).foregroundStyle(Ink.soft).lineLimit(1)
        }
        .accessibilityElement(children: .combine)
    }
}

struct Tick: View {
    var done: Bool
    var body: some View {
        ZStack {
            Circle().strokeBorder(Color.white.opacity(done ? 0 : 0.38), lineWidth: 1.8)
            Circle().fill(.white).scaleEffect(done ? 1 : 0.2).opacity(done ? 1 : 0)
            Image(systemName: "checkmark").font(.system(size: 14, weight: .bold)).foregroundStyle(.black).scaleEffect(done ? 1 : 0.4).opacity(done ? 1 : 0)
        }
        .frame(width: 34, height: 34)
        .animation(.spring(duration: 0.35, bounce: 0.4), value: done)
        .accessibilityHidden(true)
    }
}

/// Kleine Linie für den Verlauf eines Wertes
struct Spark: View {
    var values: [Double]
    var color: Color = .white

    var body: some View {
        GeometryReader { g in
            let lo = values.min() ?? 0, hi = values.max() ?? 1, span = max(0.0001, hi - lo)
            let p = values.enumerated().map { i, v in
                CGPoint(x: g.size.width * CGFloat(i) / CGFloat(max(1, values.count - 1)), y: 3 + (g.size.height - 6) * CGFloat(1 - (v - lo) / span))
            }
            Path { path in if p.count > 1 { path.addLines(p) } }
                .stroke(Color.white.opacity(0.55), style: StrokeStyle(lineWidth: 1.6, lineCap: .round, lineJoin: .round))
            if let l = p.last { Circle().fill(color).frame(width: 6, height: 6).position(l) }
        }
        .accessibilityHidden(true)
    }
}

/// Titel eines Tabs, bündig mit dem Inhalt
struct ScreenTitle<Trailing: View>: View {
    var text: String
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack {
            Text(text).font(.largeTitle.weight(.bold)).accessibilityAddTraits(.isHeader)
            Spacer()
            trailing
        }
        .frame(minHeight: 48)
        .padding(.top, 10)
    }
}

extension ScreenTitle where Trailing == EmptyView {
    init(_ text: String) { self.init(text: text) { EmptyView() } }
}

/// Hält den Bereich hinter Uhrzeit und Akku frei, wenn der Inhalt hochscrollt
struct TopEdge: ViewModifier {
    func body(content: Content) -> some View {
        content
            .overlay(alignment: .top) {
                LinearGradient(colors: [.black, .black.opacity(0)], startPoint: .top, endPoint: .bottom).frame(height: 18).allowsHitTesting(false)
            }
            .safeAreaInset(edge: .top, spacing: 0) { Color.clear.frame(height: 0).background(.black) }
    }
}

/// Nur für Screenshots im Simulator: startet weiter unten
struct DemoScroll: ViewModifier {
    @State private var at = ScrollPosition()
    func body(content: Content) -> some View {
        if let y = Demo.value("-y").flatMap(Double.init) {
            content.scrollPosition($at).task { try? await Task.sleep(for: .milliseconds(500)); at.scrollTo(y: y) }
        } else {
            content
        }
    }
}

struct Section_: View {
    var title: String
    var body: some View {
        Text(title).font(.title3.weight(.semibold)).frame(maxWidth: .infinity, alignment: .leading).accessibilityAddTraits(.isHeader)
    }
}

/// Zahl mit Minus und Plus
struct Stepper_: View {
    var text: String
    var label: String
    var size: CGFloat = 100
    var side: HorizontalAlignment = .leading
    var minus: () -> Void
    var plus: () -> Void

    var body: some View {
        VStack(alignment: side, spacing: 10) {
            VStack(alignment: side, spacing: 0) {
                Text(text).font(.tall(size)).lineLimit(1).minimumScaleFactor(0.5).contentTransition(.numericText()).animation(.snappy, value: text)
                Text(label).font(.subheadline).foregroundStyle(Ink.soft).lineLimit(1).minimumScaleFactor(0.8)
            }
            .accessibilityElement(children: .combine)
            HStack(spacing: 0) {
                key("minus", "Weniger", minus)
                Rectangle().fill(Ink.line).frame(width: 1, height: 20)
                key("plus", "Mehr", plus)
            }
            .glassEffect(.regular.interactive(), in: .capsule)
        }
        .sensoryFeedback(.selection, trigger: text)
    }

    private func key(_ icon: String, _ name: String, _ run: @escaping () -> Void) -> some View {
        Button(action: run) {
            Image(systemName: icon).font(.system(size: 17, weight: .semibold)).frame(width: 66, height: 48).contentShape(.rect)
        }
        .buttonStyle(RowButton())
        .buttonRepeatBehavior(.enabled)
        .accessibilityLabel("\(name), \(label)")
    }
}

/// Maßband mit Zeiger
struct Ruler: View, Animatable {
    /// 0…1
    var value: Double
    var color: Color = .white
    var ticks = 60
    var every = 20

    private static let air: CGFloat = 12

    var animatableData: Double {
        get { value }
        set { value = newValue }
    }

    var body: some View {
        Canvas { c, size in
            // Rundherum bleibt Luft, damit das Leuchten nicht abgeschnitten wird
            let edge = Self.air + 2
            let base = size.height - Self.air - 5, w = size.width - 2 * edge
            for i in 0...ticks {
                let t = Double(i) / Double(ticks)
                let tall = i % every == 0 ? 22.0 : 14.0
                let x = edge + w * t
                let on = t <= value + 0.001
                let p = Path { p in p.move(to: CGPoint(x: x, y: base - tall)); p.addLine(to: CGPoint(x: x, y: base)) }
                c.stroke(p, with: .color(.white.opacity(on ? 1 : 0.26)), style: StrokeStyle(lineWidth: 1.6, lineCap: .round))
            }
            let x = edge + w * min(1, max(0, value))
            let hand = Path { p in p.move(to: CGPoint(x: x, y: base - 28)); p.addLine(to: CGPoint(x: x, y: base)) }
            var lit = c
            lit.addFilter(.shadow(color: color.opacity(0.9), radius: 7))
            lit.stroke(hand, with: .color(color), style: StrokeStyle(lineWidth: 3.2, lineCap: .round))
        }
        .frame(height: 40 + 2 * Self.air)
        .padding(-Self.air)
        .accessibilityHidden(true)
    }
}

/// Auswahl aus wenigen Möglichkeiten, die weiße Fläche rutscht mit
struct Segments<T: Hashable>: View {
    var options: [T]
    var selected: T?
    var name: (T) -> String
    var tap: (T) -> Void
    @Namespace private var space
    @Environment(\.isPresented) private var sheet
    @Environment(\.onGlass) private var flat

    var body: some View {
        HStack(spacing: 0) {
            ForEach(options, id: \.self) { v in
                let on = v == selected
                Button { tap(v) } label: {
                    Text(name(v)).font(.subheadline.weight(.semibold)).foregroundStyle(on ? .black : .white).lineLimit(1).minimumScaleFactor(0.8)
                        .frame(maxWidth: .infinity, minHeight: 40)
                        .background { if on { Capsule().fill(.white).matchedGeometryEffect(id: "on", in: space) } }
                        .contentShape(.capsule)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .padding(3)
        .modifier(Groove(flat: sheet || flat))
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .animation(.snappy(duration: 0.28), value: selected)
        .sensoryFeedback(.selection, trigger: selected)
    }
}

/// Dunkelt hinter Uhrzeit und Akku ab, sobald etwas darunter durchscrollt
struct ClockFade: ViewModifier {
    var height: CGFloat
    @State private var dark = 0.0

    func body(content: Content) -> some View {
        content
            .onScrollGeometryChange(for: Double.self) { g in
                let y = Double(g.contentOffset.y + g.contentInsets.top)
                return (min(1, max(0, (y - 40) / 70)) * 20).rounded() / 20
            } action: { _, v in dark = v }
            .overlay(alignment: .top) {
                LinearGradient(stops: [.init(color: .black, location: 0), .init(color: .black.opacity(0.92), location: 0.72), .init(color: .black.opacity(0), location: 1)], startPoint: .top, endPoint: .bottom)
                    .frame(height: height).opacity(dark).allowsHitTesting(false)
            }
    }
}
