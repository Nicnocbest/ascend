import AudioToolbox
import SwiftUI
import UIKit

// MARK: Gesicht

/// Gezeichnetes Gesicht. Die Stelle, um die es gerade geht, leuchtet, und kleine Punkte zeigen, wie sich die Finger bewegen.
struct CareFace: View {
    var zones: [CareZone] = []
    var motion: CareMotion? = nil
    /// Läuft der Zähler, wandert das Licht von Stelle zu Stelle
    var wash: CareStep? = nil
    var end: Date? = nil
    /// Augen offen
    var awake = false
    /// 0…1
    var smile = 0.0
    /// Kühles, weißes Licht statt warmem
    var cool = false

    @Environment(\.accessibilityReduceMotion) private var calm

    var body: some View {
        // Licht hinter den Linien, Punkte davor. So bleiben weiße Linien weiß.
        ZStack {
            TimelineView(.animation(minimumInterval: 1 / 60, paused: calm || zones.isEmpty)) { t in
                Canvas { c, size in
                    FaceMap.light(in: c, size, zones, at: calm ? 0 : t.date.timeIntervalSinceReferenceDate, levels(t.date), cool: cool)
                }
            }
            // Läuft unten weich aus, statt an der Kante abzubrechen
            .mask { LinearGradient(stops: [.init(color: .black, location: 0.9), .init(color: .clear, location: 1)], startPoint: .top, endPoint: .bottom) }
            .id("light" + name)
            .transition(.opacity)
            FaceLines(smile: smile, awake: awake)
            TimelineView(.animation(minimumInterval: 1 / 60, paused: calm || motion == nil)) { t in
                Canvas { c, size in
                    FaceMap.hands(in: c, size, zones, motion, at: calm ? nil : clock(t.date), levels(t.date, all: motion != .glide))
                }
            }
            .id("hands" + name)
            .transition(.opacity)
        }
        .aspectRatio(CGFloat(FaceMap.width / FaceMap.height), contentMode: .fit)
        .animation(.easeInOut(duration: 0.45), value: name)
        .accessibilityHidden(true)
    }

    private var name: String { zones.map(\.rawValue).joined() + (motion?.rawValue ?? "") }

    /// Beim Zählen fängt die Bewegung mit dem Zähler an, sonst läuft sie einfach durch
    private func clock(_ now: Date) -> Double {
        guard let wash, let end, let s = wash.seconds else { return now.timeIntervalSinceReferenceDate }
        return max(0, Double(s) - end.timeIntervalSince(now))
    }

    /// Wie hell jede Stelle gerade ist. all: Im ersten Moment leuchten noch alle, Finger dürfen das nicht, sonst streichen sie überall zugleich
    private func levels(_ now: Date, all: Bool = true) -> [CareZone: Double] {
        guard let wash, let end, let s = wash.seconds else { return [:] }
        let elapsed = Double(s) - end.timeIntervalSince(now)
        // Am Anfang leuchtet noch alles, dann bleibt nur die erste Stelle an
        let turn = all ? min(1, max(0, elapsed / 0.6)) : 1
        var out: [CareZone: Double] = [:]
        for z in zones { out[z] = 1 + (wash.light(z, after: elapsed) - 1) * turn }
        return out
    }
}

/// Die Linien des Gesichts. Der Mund läuft weich mit.
private struct FaceLines: View, Animatable {
    var smile: Double
    var awake: Bool

    var animatableData: Double {
        get { smile }
        set { smile = newValue }
    }

    var body: some View {
        Canvas { c, size in FaceMap.lines(in: c, size, smile: smile, awake: awake) }
    }
}

/// Maße des Gesichts in einem Feld von 200 mal 240
enum FaceMap {
    static let width = 200.0, height = 240.0
    private static let weight = 4.2

    /// Rechnet Punkte aus dem Feld auf den Bildschirm um
    private struct Field {
        var s: Double, x: Double, y: Double
        init(_ size: CGSize) {
            s = min(Double(size.width) / FaceMap.width, Double(size.height) / FaceMap.height)
            x = (Double(size.width) - FaceMap.width * s) / 2
            y = (Double(size.height) - FaceMap.height * s) / 2
        }
        func at(_ px: Double, _ py: Double) -> CGPoint { CGPoint(x: x + px * s, y: y + py * s) }
        func at(_ p: Pt) -> CGPoint { at(p.x, p.y) }
        func dot(_ p: Pt, _ r: Double) -> Path { oval(p, r, r) }
        func oval(_ p: Pt, _ rx: Double, _ ry: Double) -> Path {
            let m = at(p)
            return Path(ellipseIn: CGRect(x: Double(m.x) - rx * s, y: Double(m.y) - ry * s, width: 2 * rx * s, height: 2 * ry * s))
        }
    }

    private static func mirror(_ p: Pt) -> Pt { Pt(x: width - p.x, y: p.y) }

    // MARK: Licht

    private struct Blob { var m: Pt; var rx: Double; var ry: Double }

    private static func blobs(_ z: CareZone) -> [Blob] {
        switch z {
        case .forehead: return [Blob(m: Pt(x: 100, y: 73), rx: 38, ry: 11)]
        case .nose: return [Blob(m: Pt(x: 100, y: 127), rx: 9, ry: 20)]
        case .cheeks: return pair(Blob(m: Pt(x: 62, y: 143), rx: 16, ry: 16))
        case .chin: return [Blob(m: Pt(x: 100, y: 189), rx: 19, ry: 9)]
        case .eyes: return pair(Blob(m: Pt(x: 73, y: 124), rx: 16, ry: 7))
        case .ears: return pair(Blob(m: Pt(x: 29, y: 111), rx: 6, ry: 13)) + [Blob(m: Pt(x: 100, y: 224), rx: 20, ry: 9)]
        case .neck: return pair(Blob(m: Pt(x: 78, y: 212), rx: 8, ry: 9))
        case .collar: return pair(Blob(m: Pt(x: 56, y: 226), rx: 17, ry: 3.5))
        }
    }

    private static func pair(_ b: Blob) -> [Blob] { [b, Blob(m: mirror(b.m), rx: b.rx, ry: b.ry)] }

    /// Weiches Licht auf den Stellen, das langsam atmet
    static func light(in c: GraphicsContext, _ size: CGSize, _ zones: [CareZone], at time: Double, _ levels: [CareZone: Double], cool: Bool = false) {
        let f = Field(size), breath = 0.86 + 0.14 * sin(time * 1.7)
        var wide = c, near = c
        wide.addFilter(.blur(radius: 12 * f.s))
        near.addFilter(.blur(radius: 5 * f.s))
        for z in zones {
            let k = (levels[z] ?? 1) * breath
            guard k > 0.01 else { continue }
            for b in blobs(z) {
                wide.fill(f.oval(b.m, b.rx * 1.4, b.ry * 1.5), with: .color((cool ? Color.white : Ink.glow).opacity((cool ? 0.42 : 0.75) * k)))
                near.fill(f.oval(b.m, b.rx * 0.85, b.ry * 0.85), with: .color((cool ? Color.white : Ink.gain).opacity((cool ? 0.55 : 0.85) * k)))
            }
        }
    }

    // MARK: Linien

    static func lines(in c: GraphicsContext, _ size: CGSize, smile: Double, awake: Bool) {
        let f = Field(size), pen = StrokeStyle(lineWidth: weight * f.s, lineCap: .round, lineJoin: .round)
        func stroke(_ p: Path) { c.stroke(p, with: .color(.white), style: pen) }
        /// Links gezeichnet, rechts gespiegelt
        func both(_ draw: (inout Path, (Double, Double) -> CGPoint) -> Void) {
            stroke(Path { p in draw(&p) { f.at($0, $1) } })
            stroke(Path { p in draw(&p) { f.at(width - $0, $1) } })
        }

        // Hals, läuft nach unten aus
        let fade = Gradient(colors: [.white.opacity(0.55), .white.opacity(0)])
        for x in [77.0, 123.0] {
            let neck = Path { p in p.move(to: f.at(x, 203)); p.addLine(to: f.at(x, 236)) }
            c.stroke(neck, with: .linearGradient(fade, startPoint: f.at(x, 206), endPoint: f.at(x, 236)), style: pen)
        }
        // Haare, zur Seite gekämmt
        let hair = Path { p in
            p.move(to: f.at(37, 95))
            p.addCurve(to: f.at(58, 27), control1: f.at(28, 68), control2: f.at(34, 38))
            p.addCurve(to: f.at(132, 14), control1: f.at(74, 6), control2: f.at(108, 2))
            p.addCurve(to: f.at(163, 95), control1: f.at(168, 22), control2: f.at(172, 62))
            p.addCurve(to: f.at(147, 60), control1: f.at(160, 80), control2: f.at(156, 68))
            p.addCurve(to: f.at(66, 40), control1: f.at(118, 68), control2: f.at(82, 62))
            p.addCurve(to: f.at(37, 95), control1: f.at(56, 56), control2: f.at(42, 68))
            p.closeSubpath()
        }
        c.fill(hair, with: .color(.white.opacity(0.12)))
        stroke(hair)
        func strand(_ a: CGPoint, _ e: CGPoint, _ way: CGPoint) {
            let line = Path { p in p.move(to: a); p.addQuadCurve(to: e, control: way) }
            c.stroke(line, with: .color(.white.opacity(0.5)), style: StrokeStyle(lineWidth: 2.2 * f.s, lineCap: .round))
        }
        strand(f.at(80, 38), f.at(140, 44), f.at(106, 54))
        strand(f.at(82, 25), f.at(146, 32), f.at(116, 34))
        // Kinn und Wangen
        stroke(Path { p in
            p.move(to: f.at(37, 95))
            p.addCurve(to: f.at(53, 167), control1: f.at(37, 122), control2: f.at(41, 146))
            p.addCurve(to: f.at(100, 206), control1: f.at(64, 188), control2: f.at(82, 206))
            p.addCurve(to: f.at(147, 167), control1: f.at(118, 206), control2: f.at(136, 188))
            p.addCurve(to: f.at(163, 95), control1: f.at(159, 146), control2: f.at(163, 122))
        })
        // Ohren
        both { p, at in
            p.move(to: at(36, 103))
            p.addCurve(to: at(27, 121), control1: at(23, 95), control2: at(21, 110))
            p.addCurve(to: at(40, 127), control1: at(30, 129), control2: at(36, 131))
        }
        // Augenbrauen
        both { p, at in
            p.move(to: at(57, 95))
            p.addQuadCurve(to: at(87, 93), control: at(72, 85))
        }
        // Augen: zu und entspannt oder offen
        if awake {
            both { p, at in
                p.move(to: at(60, 110))
                p.addQuadCurve(to: at(86, 110), control: at(73, 98))
            }
            for x in [73.0, 127.0] { c.fill(f.dot(Pt(x: x, y: 109.5), 5.4), with: .color(.white)) }
        } else {
            both { p, at in
                p.move(to: at(60, 109))
                p.addQuadCurve(to: at(86, 109), control: at(73, 119))
            }
        }
        // Nase und Mund
        stroke(Path { p in
            p.move(to: f.at(91, 143))
            p.addQuadCurve(to: f.at(109, 143), control: f.at(100, 151))
        })
        stroke(Path { p in
            p.move(to: f.at(82 - 3 * smile, 166 - 2 * smile))
            p.addQuadCurve(to: f.at(118 + 3 * smile, 166 - 2 * smile), control: f.at(100, 177 + 9 * smile))
        })
    }

    // MARK: Bewegung

    /// Punkte und Pfeile. Ohne Zeit steht das Bild still.
    static func hands(in c: GraphicsContext, _ size: CGSize, _ zones: [CareZone], _ motion: CareMotion?, at time: Double?, _ levels: [CareZone: Double]) {
        let f = Field(size)
        switch motion {
        case .circle: circles(c, f, zones, time, levels)
        case .spread: spread(c, f, zones, time)
        case .pat: pat(c, f, time)
        case .cloth: cloth(c, f, CareDrawing.cloth(at: time, held: !levels.isEmpty))
        case .glide:
            for side in [CareDrawing.shoulder, CareDrawing.shoulder.map(mirror)] {
                let line = Path { p in p.addLines(side.map { f.at($0) }) }
                let fade = Gradient(colors: [.white.opacity(0.6), .white.opacity(0)])
                c.stroke(line, with: .linearGradient(fade, startPoint: f.at(side[0]), endPoint: f.at(side[side.count - 1])), style: StrokeStyle(lineWidth: 3.2 * f.s, lineCap: .round, lineJoin: .round))
            }
            CareDrawing.glides(at: time, levels).forEach { glide(c, f, $0, time == nil) }
        case nil: break
        case .brush, .swish: break
        }
    }

    /// Der Waschlappen deckt zu, was darunter liegt
    private static func cloth(_ c: GraphicsContext, _ f: Field, _ l: CareDrawing.Cloth) {
        guard l.alpha > 0.01 else { return }
        let edge = Path { p in p.addLines(l.edge.map { f.at($0) }); p.closeSubpath() }
        c.fill(edge, with: .color(.black.opacity(0.8 * l.alpha)))
        c.fill(edge, with: .color(.white.opacity(0.24 * l.alpha)))
        let hem = Path { p in p.addLines(l.hem.map { f.at($0) }); p.closeSubpath() }
        c.stroke(hem, with: .color(.white.opacity(0.5 * l.alpha)), style: StrokeStyle(lineWidth: 1.9 * f.s, lineCap: .round, lineJoin: .round, dash: [CGFloat(4 * f.s), CGFloat(5 * f.s)]))
        let loop = Path { p in p.addLines(l.loop.map { f.at($0) }) }
        c.stroke(loop, with: .color(.white.opacity(l.alpha)), style: StrokeStyle(lineWidth: 2.6 * f.s, lineCap: .round, lineJoin: .round))
        c.stroke(edge, with: .color(.white.opacity(l.alpha)), style: StrokeStyle(lineWidth: 3.4 * f.s, lineCap: .round, lineJoin: .round))
    }

    /// Eine Fingerspitze mit Spur. Steht das Bild still, zeigt ein Pfeil die Richtung.
    private static func glide(_ c: GraphicsContext, _ f: Field, _ g: CareDrawing.Glide, _ still: Bool) {
        let l = g.trail, n = l.count
        if still {
            let a = atan2(l[n - 1].y - l[n - 3].y, l[n - 1].x - l[n - 3].x)
            let arrow = Path { p in
                p.addLines(l.map { f.at($0) })
                p.move(to: f.at(g.tip.x + 5 * cos(a + 2.5), g.tip.y + 5 * sin(a + 2.5)))
                p.addLine(to: f.at(g.tip))
                p.addLine(to: f.at(g.tip.x + 5 * cos(a - 2.5), g.tip.y + 5 * sin(a - 2.5)))
            }
            c.stroke(arrow, with: .color(.white.opacity(g.alpha)), style: StrokeStyle(lineWidth: 2.4 * f.s, lineCap: .round, lineJoin: .round))
            return
        }
        // Mehrere Stücke übereinander, so läuft die Spur weich aus
        for i in 0..<5 {
            let part = Path { p in p.addLines(l[(i * (n - 2) / 5)...].map { f.at($0) }) }
            c.stroke(part, with: .color(.white.opacity(0.2 * g.alpha)), style: StrokeStyle(lineWidth: 2.4 * f.s, lineCap: .round, lineJoin: .round))
        }
        c.fill(f.dot(g.tip, 3.6), with: .color(.white.opacity(g.alpha)))
    }

    /// Kleine Kreise mit den Fingerspitzen
    private static func circles(_ c: GraphicsContext, _ f: Field, _ zones: [CareZone], _ time: Double?, _ levels: [CareZone: Double]) {
        for z in zones {
            let k = levels[z] ?? 1
            guard k > 0.02 else { continue }
            for (m, r, way) in rounds(z) {
                let turn: Double = (time ?? 0) * 1.25 * Double.pi - Double.pi / 2
                // Fünf Bögen übereinander, so läuft die Spur weich aus
                for i in 1...5 {
                    let bow = Path { p in
                        p.addLines((0...8 * i).map { n in
                            let a = way * (turn - Double(n) * 0.115)
                            return f.at(m.x + r * cos(a), m.y + r * sin(a))
                        })
                    }
                    c.stroke(bow, with: .color(.white.opacity(0.24 * k)), style: StrokeStyle(lineWidth: 2.4 * f.s, lineCap: .round, lineJoin: .round))
                }
                let tip = Pt(x: m.x + r * cos(way * turn), y: m.y + r * sin(way * turn))
                c.fill(f.dot(tip, 3.6), with: .color(.white.opacity(k)))
            }
        }
    }

    /// Mitte, Radius und Richtung der Kreise
    private static func rounds(_ z: CareZone) -> [(Pt, Double, Double)] {
        switch z {
        case .forehead: return [(Pt(x: 78, y: 76), 7, -1), (Pt(x: 122, y: 77), 7, 1)]
        case .nose: return [(Pt(x: 100, y: 127), 6.5, 1)]
        case .cheeks: return [(Pt(x: 62, y: 143), 10, -1), (Pt(x: 138, y: 143), 10, 1)]
        case .chin: return [(Pt(x: 100, y: 190), 7, 1)]
        default: return []
        }
    }

    /// Fünf Tupfer, die nach außen verteilt werden
    private static func spread(_ c: GraphicsContext, _ f: Field, _ zones: [CareZone], _ time: Double?) {
        let round = 5.2, t = time.map { $0.truncatingRemainder(dividingBy: round) } ?? 2.9
        for (i, s) in zones.flatMap(smears).enumerated() {
            let pop = ease((t - 0.2 * Double(i)) / 0.35), gone = 1 - ease((t - 4.0) / 0.7)
            let pull = ease((t - 1.6) / 1.3)
            let pen = StrokeStyle(lineWidth: 2.6 * f.s, lineCap: .round, lineJoin: .round)
            if pull > 0.04 {
                for (bend, end) in s.ends {
                    let way = (0...12).map { quad(s.from, bend, end, pull * Double($0) / 12) }
                    let tip = way[12], a = atan2(tip.y - way[10].y, tip.x - way[10].x)
                    let arrow = Path { p in
                        p.addLines(way.map { f.at($0) })
                        p.move(to: f.at(tip.x + 5 * cos(a + 2.5), tip.y + 5 * sin(a + 2.5)))
                        p.addLine(to: f.at(tip))
                        p.addLine(to: f.at(tip.x + 5 * cos(a - 2.5), tip.y + 5 * sin(a - 2.5)))
                    }
                    c.stroke(arrow, with: .color(.white.opacity(0.92 * gone)), style: pen)
                }
            }
            c.fill(f.dot(s.from, 5.4 * pop * (1 - 0.35 * pull)), with: .color(.white.opacity(pop * gone)))
        }
    }

    private static func quad(_ a: Pt, _ b: Pt, _ c: Pt, _ t: Double) -> Pt { a * ((1 - t) * (1 - t)) + b * (2 * t * (1 - t)) + c * (t * t) }

    /// Tupfer und wohin er verteilt wird: Bogen und Ende
    private struct Smear { var from: Pt; var ends: [(Pt, Pt)] }

    private static func smears(_ z: CareZone) -> [Smear] {
        switch z {
        case .forehead: return [Smear(from: Pt(x: 100, y: 74), ends: [(Pt(x: 82, y: 72), Pt(x: 66, y: 79)), (Pt(x: 118, y: 72), Pt(x: 134, y: 79))])]
        case .nose: return [Smear(from: Pt(x: 100, y: 116), ends: [(Pt(x: 100, y: 126), Pt(x: 100, y: 136))])]
        case .cheeks: return [Smear(from: Pt(x: 68, y: 147), ends: [(Pt(x: 57, y: 145), Pt(x: 49, y: 132))]), Smear(from: Pt(x: 132, y: 147), ends: [(Pt(x: 143, y: 145), Pt(x: 151, y: 132))])]
        case .chin: return [Smear(from: Pt(x: 100, y: 191), ends: [(Pt(x: 88, y: 191), Pt(x: 76, y: 183)), (Pt(x: 112, y: 191), Pt(x: 124, y: 183))])]
        default: return []
        }
    }

    /// Drei Punkte unter jedem Auge, sanft eingeklopft
    private static func pat(_ c: GraphicsContext, _ f: Field, _ time: Double?) {
        let round = 3.4, t = time.map { $0.truncatingRemainder(dividingBy: round) } ?? 0.9
        for (i, p) in [Pt(x: 84, y: 122), Pt(x: 73, y: 126), Pt(x: 62, y: 122)].enumerated() {
            let pop = ease((t - 0.2 * Double(i)) / 0.3), gone = 1 - ease((t - 2.8) / 0.5)
            // Zweimal nacheinander antippen
            let beat = (t - 0.9 - 0.22 * Double(i)).truncatingRemainder(dividingBy: 0.95) / 0.6
            for m in [p, mirror(p)] {
                if t > 0.9 + 0.22 * Double(i), beat > 0, beat < 1 {
                    let ring = f.dot(m, 3.4 + 6 * beat)
                    c.stroke(ring, with: .color(.white.opacity(0.8 * (1 - beat) * gone)), style: StrokeStyle(lineWidth: 1.6 * f.s))
                }
                c.fill(f.dot(m, 3.5 * pop), with: .color(.white.opacity(pop * gone)))
            }
        }
    }

    private static func ease(_ v: Double) -> Double {
        let t = min(1, max(0, v))
        return t * t * (3 - 2 * t)
    }
}

// MARK: Anleitung

/// Führt Schritt für Schritt durch die Pflege
struct CareView: View {
    var moment: CareMoment
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var steps: [CareStep] = []
    @State private var at = 0
    @State private var stage = Stage.ready
    @State private var stings = false
    @State private var beat = 0

    private enum Stage: Equatable {
        case ready
        /// Der Zähler läuft bis
        case counting(Date)
        /// Der Zähler ist durch
        case after
        case finish
    }

    var body: some View {
        GeometryReader { screen in
            let tight = screen.size.height < 700
            ZStack {
                Color.black.ignoresSafeArea()
                if steps.indices.contains(at) { page(steps[at], tight) }
            }
            .animation(.easeInOut(duration: 0.3), value: stage)
            .animation(.easeInOut(duration: 0.3), value: at)
        }
        .background(.black)
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .onAppear(perform: begin)
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
        .onChange(of: at) { remember() }
        .onChange(of: stage) { remember() }
        .sensoryFeedback(.success, trigger: beat)
        .sensoryFeedback(.impact(weight: .light), trigger: at)
        .alert("Dann lass es weg", isPresented: $stings) {
            Button("Serum weglassen", role: .destructive) {
                if acid { store.acidOff() } else { store.serumOff() }
                next()
            }
            Button("Abbrechen", role: .cancel) {}
        } message: {
            Text("Wasch das Serum mit viel lauwarmem Wasser ab. Ascend lässt es ab jetzt weg. Bleibt es rot oder \(acid ? "schwillt etwas an" : "tut das Auge weh"), geh zum Arzt.")
        }
    }

    private var acid: Bool { steps.indices.contains(at) && steps[at].item == .acid }

    private func page(_ step: CareStep, _ tight: Bool) -> some View {
        VStack(spacing: 0) {
            top
            hero(step, tight)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.top, tight ? 6 : 16)
                .padding(.bottom, tight ? 8 : 18)
            // Beide Texte liegen beim Wechsel übereinander, damit nichts springt
            ZStack(alignment: .topLeading) { words(step, tight) }
                .frame(maxWidth: .infinity, minHeight: tight ? 184 : 214, alignment: .topLeading)
            buttons(step).padding(.top, tight ? 8 : 14)
        }
        .padding(.horizontal, 24)
    }

    // MARK: Ablauf

    private func begin() {
        UIApplication.shared.isIdleTimerDisabled = true
        guard steps.isEmpty else { return }
        let plan = CarePlan.steps(moment, store.data, now: Demo.now)
        steps = plan.isEmpty ? CarePlan.steps(.workout, store.data, now: Demo.now) : plan
        if let p = CareRouter.shared.resume(moment), steps.indices.contains(p.step) {
            at = p.step
            if let end = p.until { stage = end > Date() ? .counting(end) : .after }
        }
        // Nur für Screenshots
        if let n = Demo.value("-step").flatMap(Int.init) {
            at = min(max(0, n), steps.count - 1)
            stage = .ready
        }
        if let s = Demo.value("-wash").flatMap(Double.init) { stage = s > 0 ? .counting(Date().addingTimeInterval(s)) : .after }
    }

    /// Merkt sich, wo du bist, falls Face ID dazwischenkommt
    private func remember() {
        var p = CareRouter.Place(moment: moment, step: at)
        switch stage {
        case let .counting(end): p.until = end
        case .after: p.until = .distantPast
        default: break
        }
        CareRouter.shared.keep(stage == .finish ? nil : p)
    }

    private var last: Bool { at + 1 >= steps.count }

    private func next() {
        if last { finish(); return }
        at += 1
        stage = .ready
    }

    private func back() {
        if stage == .ready { at = max(0, at - 1) }
        stage = .ready
    }

    private var canBack: Bool {
        switch stage {
        case .finish: return false
        case .ready: return at > 0
        default: return true
        }
    }

    private func timeUp(_ end: Date) {
        guard case .counting = stage else { return }
        // Kein Ton, wenn du erst lange nach dem Ende zurückkommst
        if end.timeIntervalSinceNow > -2 { AudioServicesPlaySystemSound(1013) }
        beat += 1
        stage = .after
    }

    /// Kurz freuen, dann geht es zurück. So siehst du auf Home, wie der Haken ankommt.
    private func finish() {
        guard stage != .finish else { return }
        stage = .finish
        beat += 1
        store.finishCare(moment)
        Task {
            try? await Task.sleep(for: .milliseconds(1400))
            dismiss()
        }
    }

    // MARK: Kopfzeile

    private var top: some View {
        HStack(spacing: 14) {
            Button { dismiss() } label: { GlassIcon(name: "xmark", size: 15) }
                .accessibilityLabel("Schließen")
            HStack(spacing: 5) {
                ForEach(steps.indices, id: \.self) { i in
                    Capsule().fill(Color.white.opacity(i <= at ? 1 : 0.24)).frame(height: 4)
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Schritt \(at + 1) von \(steps.count)")
            Button { back() } label: { GlassIcon(name: "arrow.uturn.backward", size: 15) }
                .opacity(canBack ? 1 : 0)
                .disabled(!canBack)
                .accessibilityLabel("Einen Schritt zurück")
        }
        .buttonStyle(.plain)
        .padding(.top, 6)
    }

    // MARK: Gesicht und Produkt

    /// Das Produkt steht neben dem Kinn, dort ist Platz. Läuft der Zähler, zählt nur noch das Gesicht.
    /// Kommt etwas gar nicht ins Gesicht, ist das Produkt das ganze Bild.
    @ViewBuilder private func hero(_ step: CareStep, _ tight: Bool) -> some View {
        let picture = stage == .ready ? step.picture : nil
        if step.mouth {
            mouth(step).frame(maxWidth: .infinity, maxHeight: .infinity).overlay(alignment: .bottomTrailing) {
                if let picture { ProductButton(product: picture).frame(width: tight ? 58 : 74, height: tight ? 82 : 104, alignment: .bottom).id(at).transition(.opacity) }
            }
        } else if let picture, step.zones.isEmpty {
            ProductButton(product: picture).padding(.vertical, tight ? 10 : 28).id(at).transition(.opacity)
        } else {
            face(step).frame(maxWidth: .infinity, maxHeight: .infinity).overlay(alignment: .bottomTrailing) {
                if let picture {
                    ProductButton(product: picture).frame(width: tight ? 78 : 100, height: tight ? 104 : 140, alignment: .bottom).id(at).transition(.opacity)
                }
            }
        }
    }

    private func mouth(_ step: CareStep) -> some View {
        var end: Date?
        if case let .counting(e) = stage { end = e }
        return MouthView(motion: step.motion, end: end, seconds: step.seconds ?? 0, done: stage == .after || stage == .finish)
    }

    private func face(_ step: CareStep) -> some View {
        var g = CareFace(zones: step.zones, cool: step.item == .cool)
        switch stage {
        case .ready:
            g.motion = step.motion
            g.awake = step.item == .serum
        case let .counting(end):
            g.motion = step.motion
            g.wash = step
            g.end = end
        case .after: break
        case .finish:
            g.zones = [.forehead, .nose, .cheeks, .chin]
            g.cool = false
            g.smile = 1
        }
        return g
    }

    // MARK: Text

    @ViewBuilder private func words(_ step: CareStep, _ tight: Bool) -> some View {
        switch stage {
        case .ready:
            text(step.title, step.lines, step.product).id(at).transition(.opacity)
        case let .counting(end):
            count(step, end, tight).transition(.opacity)
        case .after:
            text(step.then ?? step.title, Array(step.lines.suffix(1))).transition(.opacity)
        case .finish:
            text("Geschafft", [bye]).transition(.opacity)
        }
    }

    private var bye: String {
        switch moment {
        case .morning: return "Dein Haken für heute ist drin."
        case .workout: return "Der Schweiß ist runter."
        case .evening: return "Schlaf gut."
        }
    }

    private func text(_ title: String, _ lines: [String], _ product: String? = nil) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.title.weight(.bold)).lineLimit(1).minimumScaleFactor(0.8).accessibilityAddTraits(.isHeader)
                // So steht es auch auf der Flasche
                if let product { Text(product).font(.title3.weight(.semibold)).lineLimit(2).minimumScaleFactor(0.8) }
            }
            ForEach(lines, id: \.self) { t in
                Text(t).font(.title3).foregroundStyle(.white.opacity(0.78)).fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    /// Große Ziffern, die man auch vom Waschbecken aus sieht. Darüber steht, welche Stelle dran ist.
    private func count(_ step: CareStep, _ end: Date, _ tight: Bool) -> some View {
        TimelineView(.periodic(from: .now, by: 0.2)) { t in
            let rest = end.timeIntervalSince(t.date), gone = Double(step.seconds ?? 0) - rest
            let left = max(0, Int(rest.rounded(.up)))
            VStack(alignment: .leading, spacing: 0) {
                Text(step.name(after: gone)).font(.title.weight(.bold))
                Text("\(left)").font(.tall(tight ? 164 : 200)).lineLimit(1).minimumScaleFactor(0.5).frame(height: tight ? 142 : 172).padding(.leading, -6)
                    .contentTransition(.numericText(countsDown: true)).animation(.snappy, value: left)
                    .accessibilityLabel("Noch \(left) Sekunden")
            }
            .onChange(of: left) { _, n in if n == 0 { timeUp(end) } }
            // Beim Putzen schaust du nicht aufs Display. Kommt das nächste Viertel, tippt es kurz.
            .onChange(of: step.part(after: gone)) { a, b in if a != nil, b != nil, left > 0 { beat += 1 } }
        }
    }

    // MARK: Knöpfe

    private func buttons(_ step: CareStep) -> some View {
        let side = second(step)
        // Bei Papa fehlt manches. Einmal antippen, dann kommt es dort nicht mehr dran.
        let lacking = stage == .ready && CarePlan.optional(step) && store.data.place(on: CarePlan.day(moment, now: Demo.now)) == .dad
        return VStack(spacing: 0) {
            Button(first(step)) { tap(step) }.buttonStyle(SolidButton(quiet: counting))
            HStack(spacing: 8) {
                if side != nil || !lacking {
                    Button(side ?? " ") { tapSecond(step) }
                        .frame(maxWidth: .infinity, minHeight: 44).buttonStyle(RowButton())
                        .opacity(side == nil ? 0 : 1)
                        .disabled(side == nil)
                        .accessibilityHidden(side == nil)
                }
                if lacking { Button("Hab ich hier nicht") { lack(step) }.frame(maxWidth: .infinity, minHeight: 44).buttonStyle(RowButton()) }
            }
            .font(.subheadline).foregroundStyle(Ink.soft).lineLimit(1).minimumScaleFactor(0.8).padding(.vertical, 2)
        }
        .opacity(stage == .finish ? 0 : 1)
        .disabled(stage == .finish)
    }

    private var counting: Bool { if case .counting = stage { return true } else { return false } }

    private func first(_ step: CareStep) -> String {
        switch stage {
        case .ready where step.seconds != nil: return "Los"
        case .counting: return "Weiter"
        default: return last ? "Fertig" : "Weiter"
        }
    }

    private func tap(_ step: CareStep) {
        switch stage {
        case .ready:
            if let s = step.seconds { stage = .counting(Date().addingTimeInterval(Double(s))) } else { next() }
        case .counting: stage = .after
        case .after: next()
        case .finish: break
        }
    }

    private func second(_ step: CareStep) -> String? {
        switch stage {
        case .ready: return step.seconds != nil ? "Ohne Timer weiter" : burns(step) ? "Es brennt" : nil
        default: return nil
        }
    }

    private func tapSecond(_ step: CareStep) {
        if burns(step) { stings = true } else { next() }
    }

    /// Der Rest rückt nach. Ohne Reiniger wird daraus Waschen mit Wasser.
    private func lack(_ step: CareStep) {
        store.lack(step.item)
        let plan = CarePlan.steps(moment, store.data, now: Demo.now)
        guard plan.indices.contains(at) else { finish(); return }
        withAnimation(.easeInOut(duration: 0.3)) { steps = plan }
        beat += 1
    }

    /// Bei beiden Seren lässt sich das direkt sagen. Beim ersten Testabend war noch nichts auf der Haut, aber auch da darf man es sich anders überlegen.
    private func burns(_ step: CareStep) -> Bool { step.item == .serum || step.item == .acid
    }
}

// MARK: Startseite

/// Die Zeile auf Home: einrichten, was gerade dran ist und ob die bestellten Seren da sind
struct CareCard: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dynamicTypeSize) private var type
    @State private var setup = false
    /// Kurze Antwort, nachdem ein Serum angekommen ist
    @State private var note: String?
    /// Die Haut verträgt es, jetzt noch: wann war es zuletzt drauf?
    @State private var since = false

    var body: some View {
        // Hier gelesen und nicht erst im TimelineView, sonst kommt die Antwort manchmal nicht an
        let note = self.note
        // Jede Minute neu, denn was dran ist, hängt an der Uhrzeit
        TimelineView(.everyMinute) { _ in
            VStack(alignment: .leading, spacing: 0) {
                if let card = CarePlan.card(store.data, now: Demo.now) {
                    row("Pflege", card.text, card.done) { CareRouter.shared.open = card.moment }
                    if let note { Text(note).font(.subheadline).foregroundStyle(Ink.soft).fixedSize(horizontal: false, vertical: true).padding(.bottom, 16) }
                    if let parcel {
                        Hairline()
                        question(parcel)
                    } else if CarePlan.asksAcid(store.data, on: CarePlan.day(.evening, now: Demo.now)) {
                        Hairline()
                        trust
                    }
                } else {
                    row("Pflege einrichten", "Waschen, eincremen, erinnern lassen", nil) { setup = true }
                }
            }
        }
        .sheet(isPresented: $setup) { CareSetup() }
        .onAppear { if Demo.value("-open") == "care-setup" { setup = true } }
        .onDisappear { self.note = nil }
    }

    private func row(_ title: String, _ detail: String, _ done: Bool?, _ run: @escaping () -> Void) -> some View {
        Button(action: run) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.body.weight(.semibold))
                    Text(detail).font(.subheadline).foregroundStyle(Ink.soft).lineLimit(type.isAccessibilitySize ? 3 : 1).minimumScaleFactor(0.85).multilineTextAlignment(.leading)
                }
                Spacer(minLength: 12)
                if let done {
                    // Von hier fliegt auf Home der Funke zum Berg
                    Tick(done: done).anchorPreference(key: Spots.self, value: .center) { ["care": $0] }
                } else {
                    Image(systemName: "chevron.right").font(.system(size: 14, weight: .semibold)).foregroundStyle(Ink.faint)
                }
            }
            .frame(minHeight: 72)
        }
        .buttonStyle(RowButton())
        .accessibilityValue(done.map { $0 ? "Erledigt" : "Offen" } ?? "")
    }

    /// Was da sein müsste, eins nach dem anderen
    private var parcel: Product? {
        if CarePlan.serum(store.data, on: store.today) == .ask { return .serum }
        return CarePlan.acid(store.data, on: store.today) == .ask ? .acid : nil
    }

    private func question(_ p: Product) -> some View {
        ask(p, p == .acid ? "Ist das Serum mit Salicylsäure da?" : "Ist dein Augenserum da?", nil, "Ja, ist da", { arrived(p) }, "Noch nicht") {
            withAnimation(.snappy) { p == .acid ? store.acidLater() : store.serumLater() }
        }
    }

    /// Der Test am Unterarm geht drei Abende. Wer es schon verträgt, macht gleich weiter.
    @ViewBuilder private var trust: some View {
        if since {
            ask(.acid, "Schon auf der Nase benutzt?", "Heute oder gestern? Danach bleiben zwei Abende frei.", "Ja", { fine(face: true) }, "Nein") { fine(face: false) }
        } else {
            ask(.acid, "Verträgst du die Salicylsäure?", "Schon probiert, ohne dass es brennt oder rot wird.", "Ja, alles gut", {
                withAnimation(.snappy) { since = true }
            }, "Erst testen") {
                withAnimation(.snappy) {
                    store.acidTest()
                    note = "Drei Abende je ein Tropfen am Unterarm. Steht dann in deiner Anleitung."
                }
            }
        }
    }

    private func fine(face: Bool) {
        withAnimation(.snappy) {
            store.acidFine(face: face)
            since = false
            if case let .pause(day) = CarePlan.acid(store.data, on: CarePlan.day(.evening, now: Demo.now)) {
                note = "Dann geht es am \(day.longName) weiter, jeden dritten Abend auf die Nase."
            } else {
                note = "Dann kommt es heute Abend auf die Nase, danach jeden dritten Abend."
            }
        }
    }

    private func ask(_ p: Product, _ title: String, _ more: String?, _ yes: String, _ agree: @escaping () -> Void, _ no: String, _ refuse: @escaping () -> Void) -> some View {
        HStack(spacing: 14) {
            ProductView(product: p).frame(width: 56, height: 84)
            VStack(alignment: .leading, spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(title).font(.body.weight(.semibold))
                    if let more { Text(more).font(.subheadline).foregroundStyle(Ink.soft) }
                }
                .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 10) {
                    Button(action: agree) {
                        Text(yes).font(.subheadline.weight(.semibold)).foregroundStyle(.black).frame(maxWidth: .infinity, minHeight: 46).background(.white, in: .capsule)
                    }
                    Button(action: refuse) {
                        Text(no).font(.subheadline.weight(.semibold)).frame(maxWidth: .infinity, minHeight: 46).modifier(Pill()).contentShape(.capsule)
                    }
                }
                .buttonStyle(RowButton())
            }
        }
        .padding(.vertical, 16)
        .id(title)
        .transition(.opacity)
    }

    private func arrived(_ p: Product) {
        let now = CarePlan.serumStart(store.data, now: Demo.now) == store.today
        withAnimation(.snappy) {
            if p == .acid {
                // Danach kommt gleich die Frage, ob du es schon verträgst
                store.acidHere()
                note = nil
            } else {
                store.serumHere()
                note = now ? "Das Serum ist jetzt in deiner Anleitung." : "Ab morgen früh ist das Serum in deiner Anleitung."
            }
        }
    }
}

// MARK: Einrichten

/// Was du hast und woran erinnert wird. Beim ersten Mal und später zum Ändern.
struct CareSetup: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @State private var care = Care(from: .today)
    @State private var morning = true
    @State private var time = Date()
    @State private var loaded = false
    @State private var blocked = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text("Deine Pflege").font(.title.weight(.bold)).padding(.top, 30).accessibilityAddTraits(.isHeader)
                Text("Kurz und sanft. Einmal am Tag zählt.").foregroundStyle(Ink.soft).fixedSize(horizontal: false, vertical: true).padding(.top, 6)
                products
                Section_(title: "Am Morgen").padding(.top, 30).padding(.bottom, 4)
                if care.items.contains(.wash) {
                    Toggle(isOn: Binding(get: { care.isMild(store.today) }, set: { care.setMild($0, today: store.today) })) { two("Morgens nur Wasser", mild) }.frame(minHeight: 72)
                    Hairline()
                }
                Toggle(isOn: Binding(get: { care.puff != false }, set: { care.puff = $0 ? nil : false })) { two("Morgens gegen Schwellungen", "Kühlen und Gesichtsmassage, keine zwei Minuten") }.frame(minHeight: 72)
                Section_(title: "Erinnern").padding(.top, 30).padding(.bottom, 4)
                Toggle(isOn: $care.afterWorkout) { two("Nach dem Training", "Zehn Minuten nach dem Ende") }.frame(minHeight: 72)
                Hairline()
                Toggle(isOn: $morning) { two("Morgens", "Pflege und Tagesform zusammen") }.frame(minHeight: 72)
                if morning {
                    DatePicker(News.waits(store.data) ? "An Schultagen spätestens" : "An Schultagen", selection: $time, displayedComponents: .hourAndMinute).padding(.bottom, 14)
                }
                Hairline()
                Toggle(isOn: $care.evening) { two("Abends", store.data.settings.bedtime == true ? "Zusammen mit der Schlafenszeit" : "Um 21 Uhr waschen und eincremen") }.frame(minHeight: 72)
                Text("Brennt etwas oder wird es rot, lass es weg. Tut ein Pickel richtig weh oder bleiben Narben, geh zum Hautarzt.")
                    .font(.footnote).foregroundStyle(Ink.soft).fixedSize(horizontal: false, vertical: true).padding(.top, 14)
            }
            .tint(Ink.gain)
            .animation(.snappy, value: morning)
            .animation(.snappy, value: care.items)
            .padding(.horizontal, 24)
            .padding(.bottom, 12)
        }
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.interactively)
        .modifier(DemoScroll())
        .safeAreaInset(edge: .bottom, spacing: 0) {
            Button(store.data.care == nil ? "Einrichten" : "Speichern", action: save)
                .buttonStyle(SolidButton()).padding(.horizontal, 24).padding(.top, 16).padding(.bottom, 8)
                .background { LinearGradient(colors: [.black.opacity(0), .black], startPoint: .top, endPoint: .init(x: 0.5, y: 0.35)).ignoresSafeArea() }
        }
        .background(.black)
        .onAppear(perform: load)
        .alert("Mitteilungen sind aus", isPresented: $blocked) {
            Button("Einstellungen öffnen") {
                if let u = URL(string: UIApplication.openSettingsURLString) { openURL(u) }
                dismiss()
            }
            Button("Ohne Erinnerung", role: .cancel) { dismiss() }
        } message: {
            Text("Erlaub sie in den iPhone-Einstellungen unter Ascend. Die Pflege ist trotzdem gespeichert.")
        }
    }

    // MARK: Zeilen

    private func two(_ title: String, _ note: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(title).font(.body.weight(.semibold))
            Text(note).font(.subheadline).foregroundStyle(Ink.soft)
        }
        .multilineTextAlignment(.leading)
        .fixedSize(horizontal: false, vertical: true)
    }

    private var products: some View {
        VStack(alignment: .leading, spacing: 0) {
            Section_(title: "Zähne").padding(.top, 28).padding(.bottom, 4)
            habit(.toothpaste, "Zähne putzen", care.product(.teeth) == Care.names[.teeth] ? "Morgens normale Zahnpasta, abends die weiße" : "Morgens und abends", care.teeth == true) { care.teeth = care.teeth != true }
            if care.teeth == true { name(.teeth) }
            Hairline()
            habit(.floss, "Zahnseide", "Abends vor dem Putzen", care.floss == true) { care.floss = care.floss != true }
            Hairline()
            habit(.mouthwash, "Mundspülung", "Vor dem Putzen, damit das Fluorid danach drauf bleibt", care.rinse == true) { care.rinse = care.rinse != true }
            Section_(title: "Das hast du").padding(.top, 28)
            Text("Tipp auf ein Bild, um dein eigenes Foto zu nehmen.").font(.footnote).foregroundStyle(Ink.soft).fixedSize(horizontal: false, vertical: true).padding(.top, 2).padding(.bottom, 4)
            item(.wash, .wash, "Mild und ohne Körnchen")
            Hairline()
            item(.cream, .cream, "Am besten ohne Duftstoffe")
            Hairline()
            item(.sun, .sun, CarePlan.peels(draft, on: store.today) ? "Mit Salicylsäure jeden Morgen" : "Kommt von März bis September dazu")
            Hairline()
            habit(.balm, "Nasensalbe", "Morgens und abends zum Schluss", care.balm != nil && care.balm?.off != true) {
                if care.balm == nil || care.balm?.off == true { care.balm = .init(from: store.today) } else { care.balm?.off = true }
            }
            if care.balm != nil, care.balm?.off != true { name(.balm) }
            Hairline()
            serum
            if care.serumFrom != nil || care.serumDue != nil { name(.serum) }
            Hairline()
            acid
            if care.acid?.off != true {
                name(.acid)
                Toggle(isOn: Binding(get: { care.acid?.wide != true }, set: { on in
                    var a = care.acid ?? .init()
                    a.wide = on ? nil : true
                    care.acid = a
                })) { two("Nur auf die Nase", "Aus heißt: Stirn, Nase und Kinn") }.frame(minHeight: 72)
            }
            if store.data.placeFor.values.contains(.dad), !packed.isEmpty { dad }
        }
    }

    /// Zähne und Mundspülung: an oder aus, mit Bild zum Austauschen
    private func habit(_ p: Product, _ title: String, _ note: String, _ on: Bool, _ flip: @escaping () -> Void) -> some View {
        HStack(spacing: 14) {
            small(p)
            Button(action: flip) {
                HStack(spacing: 12) {
                    two(title, note)
                    Spacer(minLength: 0)
                    Tick(done: on)
                }
                .frame(minHeight: 84)
            }
            .buttonStyle(RowButton())
            .sensoryFeedback(.selection, trigger: on)
            .accessibilityAddTraits(on ? .isSelected : [])
        }
    }

    /// Was du benutzt und bei Papa fehlen kann
    private var packed: [CareItem] {
        (care.floss == true ? [.floss] : []) + (care.rinse == true ? [.rinse] : []) + care.items.filter { [.wash, .cream, .sun].contains($0) }
            + (care.serumFrom != nil ? [.serum] : []) + (care.acid?.from != nil && care.acid?.off != true ? [.acid] : [])
            + (care.balm != nil && care.balm?.off != true ? [.balm] : [])
    }

    private var dad: some View {
        VStack(alignment: .leading, spacing: 0) {
            Section_(title: "Bei Papa dabei").padding(.top, 28)
            Text("Was aus ist, kommt an Papa-Tagen nicht dran.").font(.footnote).foregroundStyle(Ink.soft).padding(.top, 2).padding(.bottom, 4)
            ForEach(packed, id: \.self) { i in
                Toggle(isOn: Binding(get: { !care.misses(i) }, set: { care.miss(i, !$0) })) { Text(i.label).font(.body.weight(.semibold)) }.frame(minHeight: 56)
                if i != packed.last { Hairline() }
            }
        }
    }

    /// So heißt es in der Anleitung. Leer heißt: ohne Namen
    private func name(_ i: CareItem) -> some View {
        TextField("Name, zum Beispiel vom Etikett", text: Binding(get: { care.products?[i.rawValue] ?? Care.names[i] ?? "" }, set: { care.rename(i, $0) }))
            .font(.subheadline.weight(.semibold))
            .autocorrectionDisabled()
            .submitLabel(.done)
            .padding(.horizontal, 14)
            .frame(minHeight: 44)
            .background(Ink.fill, in: .rect(cornerRadius: 12))
            .padding(.bottom, 16)
            .accessibilityLabel("\(i.label), Name")
            .transition(.opacity)
    }

    /// Bis wann der Reiniger morgens wegbleibt
    private var mild: String {
        guard care.isMild(store.today) else { return "Reiniger morgens und abends" }
        return "Bis \((care.mild ?? Care.mildUntil).dayMonth), der Reiniger kommt abends"
    }

    /// Kleines Bild vor jeder Zeile, zum Austauschen
    private func small(_ p: Product) -> some View { ProductButton(product: p).frame(width: 40, height: 60) }

    @ViewBuilder private func item(_ i: CareItem, _ p: Product, _ note: String) -> some View {
        let on = care.items.contains(i)
        HStack(spacing: 14) {
            small(p)
            Button {
                // Immer in der Reihenfolge, in der es drankommt
                let now = on ? care.items.filter { $0 != i } : care.items + [i]
                care.items = CareItem.owned.filter { now.contains($0) }
            } label: {
                HStack(spacing: 12) {
                    two(i.label, note)
                    Spacer(minLength: 0)
                    Tick(done: on)
                }
                .frame(minHeight: 84)
            }
            .buttonStyle(RowButton())
            .sensoryFeedback(.selection, trigger: on)
            .accessibilityAddTraits(on ? .isSelected : [])
        }
        if on { name(i) }
    }

    // MARK: Augenserum

    /// Stand mit dem, was hier gerade eingestellt ist
    private var draft: AppData {
        var d = store.data
        d.care = care
        return d
    }

    private var serum: some View {
        let state = CarePlan.serum(draft, on: store.today)
        return HStack(spacing: 14) {
            small(.serum)
            two(CareItem.serum.label, about(state))
            Spacer(minLength: 0)
            switch state {
            case .ordered, .ask:
                Button(action: arrive) {
                    Text("Ist da").font(.subheadline.weight(.semibold)).foregroundStyle(.black).padding(.horizontal, 18).frame(minHeight: 44).background(.white, in: .capsule)
                }
                .buttonStyle(RowButton())
            default:
                let on = care.serumFrom != nil
                Button {
                    if on { care.serumFrom = nil; care.serumDue = nil } else { arrive() }
                } label: { Tick(done: on).frame(minWidth: 44, minHeight: 44, alignment: .trailing).contentShape(.rect) }
                    .buttonStyle(RowButton())
                    .accessibilityLabel(CareItem.serum.label)
                    .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .frame(minHeight: 84)
        .animation(.snappy, value: care.serumFrom)
    }

    // MARK: Salicylsäure

    /// Zu welchem Abend die Pflege gerade zählt
    private var night: Day { CarePlan.day(.evening, now: Demo.now) }

    private var acid: some View {
        let state = CarePlan.acid(draft, on: night)
        return HStack(spacing: 14) {
            small(.acid)
            two(CareItem.acid.label, about(state))
            Spacer(minLength: 0)
            switch state {
            case .ordered, .ask:
                Button { bring() } label: {
                    Text("Ist da").font(.subheadline.weight(.semibold)).foregroundStyle(.black).padding(.horizontal, 18).frame(minHeight: 44).background(.white, in: .capsule)
                }
                .buttonStyle(RowButton())
            default:
                let on = state != .none
                Button { if on { care.acid?.off = true } else { bring() } } label: { Tick(done: on).frame(minWidth: 44, minHeight: 44, alignment: .trailing).contentShape(.rect) }
                    .buttonStyle(RowButton())
                    .accessibilityLabel(CareItem.acid.label)
                    .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .frame(minHeight: 84)
        .animation(.snappy, value: care.acid)
    }

    private func bring() {
        var a = care.acid ?? .init()
        (a.from, a.off) = (a.from ?? night, nil)
        care.acid = a
    }

    private func about(_ s: CarePlan.Night) -> String {
        switch s {
        case .none: return "Gerade nicht dabei"
        case let .ordered(day): return "Bestellt, kommt am \(day.longName), \(day.dayMonth)"
        case .ask: return "Bestellt, müsste bald da sein"
        case let .test(n): return "Abends, erst am Unterarm testen. Heute ist Abend \(n) von \(CarePlan.tests)."
        case .tonight: return care.acid?.wide == true ? "Heute Abend dran, sonst jeden dritten Abend" : "Heute Abend auf die Nase, sonst jeden dritten Abend"
        case let .pause(day): return day == night + 1 ? "Morgen Abend geht es weiter" : "Jeden dritten Abend, wieder am \(day.longName)"
        }
    }

    // MARK: Ist da

    private func arrive() { care.serumFrom = CarePlan.serumStart(draft, now: Demo.now) }

    private func about(_ s: CarePlan.Serum) -> String {
        switch s {
        case .none: return "Gerade nicht dabei"
        case let .ordered(day): return "Bestellt, kommt ab \(day.longName), \(day.dayMonth)"
        case .ask: return "Bestellt, müsste bald da sein"
        case .soon: return "Ab morgen früh dabei, beim ersten Mal nur wenig"
        case let .active(first): return first ? "Morgens dabei, beim ersten Mal nur wenig" : "Morgens nach dem Waschen"
        }
    }

    // MARK: Laden und Speichern

    private func load() {
        guard !loaded else { return }
        loaded = true
        let s = store.data.settings
        if let c = store.data.care {
            care = c
            morning = s.morningReminder
        } else {
            care = Care(from: CarePlan.start(store.data, today: store.today), teeth: true, rinse: true, floss: true, balm: .init(from: store.today, off: true))
        }
        time = Calendar.current.date(from: DateComponents(hour: s.reminderHour, minute: s.reminderMinute)) ?? Date()
    }

    private func save() {
        Task {
            let wanted = care.afterWorkout || morning || care.evening
            let ok = wanted ? await Notifier.allow() : true
            let c = Calendar.current.dateComponents([.hour, .minute], from: time)
            store.update { d in
                d.settings.morningReminder = morning && ok
                d.settings.reminderHour = c.hour ?? 7
                d.settings.reminderMinute = c.minute ?? 0
            }
            store.setCare(care)
            if ok { dismiss() } else { blocked = true }
        }
    }
}
