import SwiftUI

/// Schwarz, Weiß und eine Farbe. Die Farbe gehört nur dem, was gewachsen ist.
enum Ink {
    static let soft = Color.white.opacity(0.62)
    static let faint = Color.white.opacity(0.34)
    static let line = Color.white.opacity(0.16)
    static let fill = Color.white.opacity(0.11)
    static let gain = Color(red: 254 / 255, green: 195 / 255, blue: 148 / 255)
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
            .frame(maxWidth: .infinity, minHeight: 54)
            .background(quiet ? Ink.fill : Color.white, in: .capsule)
            .opacity(on ? 1 : 0.35)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.snappy(duration: 0.18), value: configuration.isPressed)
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
            Image(systemName: "checkmark").font(.system(size: 13, weight: .bold)).foregroundStyle(.black).opacity(done ? 1 : 0)
        }
        .frame(width: 30, height: 30)
        .animation(.snappy(duration: 0.28), value: done)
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
    var size: CGFloat = 96
    var minus: () -> Void
    var plus: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 0) {
                Text(text).font(.tall(size)).lineLimit(1).minimumScaleFactor(0.5).contentTransition(.numericText()).animation(.snappy, value: text)
                Text(label).font(.subheadline).foregroundStyle(Ink.soft).lineLimit(1).minimumScaleFactor(0.8)
            }
            .accessibilityElement(children: .combine)
            HStack(spacing: 8) {
                key("minus", "Weniger", minus)
                key("plus", "Mehr", plus)
            }
        }
    }

    private func key(_ icon: String, _ name: String, _ run: @escaping () -> Void) -> some View {
        Button(action: run) {
            Image(systemName: icon).font(.system(size: 17, weight: .semibold)).frame(width: 60, height: 44).background(Ink.fill, in: .capsule)
        }
        .buttonStyle(RowButton())
        .buttonRepeatBehavior(.enabled)
        .accessibilityLabel("\(name), \(label)")
    }
}
