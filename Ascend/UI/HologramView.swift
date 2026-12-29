import SwiftUI
import UIKit

/// Was das Hologramm zeigt und wie der Kopf gerade steht. SwiftUI beobachtet sie nicht: Dreht er sich, wird nur das Bild neu gezeichnet und nicht die ganze Seite.
@MainActor
final class HoloModel {
    /// Das Punktmuster und die Formen darauf, von früher bis heute
    struct Look {
        var grid: HoloGrid
        var forms: [HoloGrid.Form]
        /// Wann jeder Punkt beim Scannen dazukam
        var born: [Float]? = nil
        /// Je Form, wie stark sich jede Stelle seit der ersten verändert hat, 0 bis 1
        var change: [[Float]] = []
        /// So hoch reicht er mit Haaren. Mit viel davon rückt die Ansicht ein Stück weg, sonst wäre er oben und an den Seiten abgeschnitten.
        var peak: Float = 0
    }

    var look: Look? { didSet { seen += 1 } }
    fileprivate var seen = 0

    /// Welche Form zu sehen ist. 0,5 liegt halb zwischen der ersten und der zweiten.
    var at: Float = 0
    /// So viele mm passen in die Höhe der Ansicht
    var tall: Float = 300
    /// Diese Höhe am Kopf liegt in der Mitte
    var middle: Float = 6
    var zoom: Float = 1
    var bright: Float = 1
    /// Dreht sich von allein, solange niemand zieht
    var turns = true
    /// Wie im Spiegel
    var mirror = false
    /// Zeit beim Scannen, für frisch Gescanntes
    var now: Float?

    private var yaw: Float = 0, pitch: Float = 4, roll: Float = 0, size: Float = 1, clock = 0.0
    private var goal: (yaw: Float, pitch: Float, roll: Float)?
    /// Grad pro Sekunde
    private var spin: Float = 0
    private var finger: (p: CGPoint, t: Double)?
    private var pinch: Float?
    private struct Ear { var front: Float, gaze: Float, midFront: Float, midGaze: Float }
    private var ear: Ear?
    /// Zuletzt mit den AirPods bewegt
    private var stirred = -99.0
    private var line: (from: Double, long: Double, reveal: Bool)?
    fileprivate private(set) var shown: Float = 0
    /// Punkte auf dem Display je mm
    private var dense: Float = 1.6

    // MARK: Bewegen

    /// Sofort so hinstellen. Plus schaut nach rechts und nach unten.
    func stand(_ yaw: Float, _ pitch: Float) { (self.yaw, self.pitch, roll, spin, goal) = (yaw, pitch, 0, 0, nil) }

    /// Dreht sich weich dorthin. pitch: nach oben ist plus
    func aim(_ yaw: Float, _ pitch: Float, _ roll: Float) { goal = (yaw, -pitch, roll) }

    /// Nach einer ganzen Runde zählt der Winkel von vorn, sonst dreht er sich beim nächsten Mal erst wieder zurück
    func unwind() { yaw = remainder(yaw, 360) }

    /// Niemand gibt mehr vor, wohin er schaut
    func free() { goal = nil }

    /// Mit AirPods im Ohr: Bewegst du den Kopf, macht er es nach wie ein Spiegel. Hältst du still, dreht er sich bald wieder von allein.
    /// front: Grad nach vorn, gaze: Blick, links ist plus
    func follow(_ front: Double, _ gaze: Double) {
        let f = Float(front), g = Float(gaze)
        guard let e = ear else { ear = Ear(front: f, gaze: g, midFront: f, midGaze: g); return }
        // Was du sowieso die ganze Zeit machst, ist die Mitte
        ear = Ear(front: f, gaze: g, midFront: e.midFront + (f - e.midFront) * 0.012, midGaze: e.midGaze + (g - e.midGaze) * 0.012)
        if abs(f - e.midFront) > 9 || abs(g - e.midGaze) > 12 { stirred = clock }
    }

    /// Der Finger ist jetzt hier. Die Stelle darunter wandert mit.
    func drag(_ p: CGPoint) {
        let t = ProcessInfo.processInfo.systemUptime
        defer { finger = (p, t) }
        guard let f = finger, pinch == nil else { spin = 0; return }
        let k = 57.3 / (92 * dense), dx = Float(p.x - f.p.x) * k, dt = Float(max(0.004, t - f.t))
        yaw += dx
        pitch = max(-45, min(45, pitch + Float(p.y - f.p.y) * k * 0.8))
        spin += (dx / dt - spin) * 0.4
    }

    /// Losgelassen: dreht mit Schwung weiter
    func drop() {
        // Lag der Finger zuletzt still, gibt es keinen
        if let f = finger, ProcessInfo.processInfo.systemUptime - f.t > 0.08 { spin = 0 }
        spin = max(-720, min(720, spin))
        finger = nil
    }

    func pinch(_ k: Double) {
        let from = pinch ?? zoom
        pinch = from
        zoom = max(1, min(3.2, from * Float(k)))
    }

    func pinched() { pinch = nil; if zoom < 1.08 { zoom = 1 } }

    /// Eine Linie aus Licht fährt von oben nach unten durch. reveal: Ergänztes erscheint erst hinter ihr
    func sweep(_ seconds: Double, reveal: Bool = false) { line = (clock, seconds, reveal) }

    /// Der vordere Teil ist oft zu sehen, der hintere nur kurz
    private var calm: Float { turns ? 17 - 8 * cos(yaw * .pi / 180) : 0 }

    fileprivate func step(_ time: Double) {
        let dt = Float(max(0, min(0.05, time - clock)))
        if clock == 0 { line?.from = time }
        clock = time
        func near(_ v: inout Float, _ to: Float, _ speed: Float) { v = abs(to - v) < 0.002 ? to : v + (to - v) * (1 - exp(-dt * speed)) }
        if let g = goal {
            near(&yaw, g.yaw, 15)
            near(&pitch, g.pitch, 15)
            near(&roll, g.roll, 15)
        } else if finger == nil, let e = ear, time - stirred < 3.5 {
            // Kürzester Weg nach vorn
            yaw = remainder(yaw, 360)
            near(&yaw, -(e.gaze - e.midGaze) * 1.15, 7)
            near(&pitch, max(-40, min(40, 4 + e.front - e.midFront)), 7)
            spin = 0
        } else if finger == nil {
            near(&spin, spin < 0 ? -calm : calm, abs(spin) > 60 ? 1.6 : 2.4)
            yaw += spin * dt
            if turns || spin != 0 { near(&pitch, 4, 1.2) }
            near(&roll, 0, 3)
        }
        near(&shown, at, 14)
        near(&size, zoom, pinch == nil ? 5 : 40)
        if let l = line, time - l.from > l.long { line = nil }
    }

    fileprivate func view(_ W: Int, _ H: Int) -> HoloView {
        let extra = max(0, (look?.peak ?? 0) - 138), k = Float(H) / tall * size * 283 / (283 + extra)
        dense = k / 3
        var v = HoloView(yaw: yaw, pitch: pitch, roll: roll, scale: k, x: Float(W) / 2, y: Float(H) / 2 + (middle + extra * 0.4) * k)
        // Zwischen zwei Reihen bleibt etwa gleich viel Schwarz, egal wie groß er ist
        v.dot = max(1, min(3.4, (look?.grid.high ?? HeadMap.step) * k * 0.25))
        if let l = line {
            let u = Float(max(0, min(1, (clock - l.from) / l.long)))
            v.scan = 172 - 326 * u
            if l.reveal { v.reveal = v.scan }
        }
        (v.now, v.bright, v.mirror) = (look?.born == nil ? nil : now, bright, mirror)
        return v
    }
}

/// Ein Kopf aus Lichtpunkten
struct Hologram: View {
    let model: HoloModel
    /// Sieht gerade niemand hin, steht er still
    var live = true
    var rate: Double?

    var body: some View {
        TimelineView(.animation(minimumInterval: rate.map { 1 / $0 }, paused: !live)) { t in
            HoloCanvas(model: model, time: t.date.timeIntervalSinceReferenceDate)
        }
    }
}

private struct HoloCanvas: UIViewRepresentable {
    let model: HoloModel
    var time: Double

    func makeUIView(context: Context) -> HoloSurface {
        let v = HoloSurface()
        (v.isOpaque, v.isUserInteractionEnabled) = (false, false)
        return v
    }

    func updateUIView(_ v: HoloSurface, context: Context) { v.tick(model, time) }
}

/// Das Bild. Gezeichnet wird neben der Oberfläche und nur, wenn sich etwas geändert hat. Kommt es nicht nach, fallen Bilder aus, statt dass etwas hakt.
@MainActor
private final class HoloSurface: UIView {
    private struct Shot: Equatable { var view: HoloView, seen: Int, at: Float, w: Int, h: Int }

    private let queue = DispatchQueue(label: "de.nicnocc.ascend.hologramm", qos: .userInteractive)
    private let paint = HoloPaint()
    private var busy = false, last: Shot?

    func tick(_ m: HoloModel, _ time: Double) {
        m.step(time)
        let w = Int(bounds.width * 3), h = Int(bounds.height * 3)
        guard !busy, let look = m.look, !look.forms.isEmpty, w > 60, h > 60 else { return }
        let shot = Shot(view: m.view(w, h), seen: m.seen, at: m.shown, w: w, h: h)
        guard shot != last else { return }
        last = shot
        busy = true
        queue.async { [paint] in
            let image = Self.draw(paint, look, shot)
            DispatchQueue.main.async { [weak self] in
                self?.layer.contents = image
                self?.busy = false
            }
        }
    }

    nonisolated private static func draw(_ paint: HoloPaint, _ look: HoloModel.Look, _ s: Shot) -> CGImage? {
        let n = look.forms.count, i = max(0, min(n - 1, Int(s.at))), e = min(n - 1, i + 1), t = max(0, min(1, s.at - Float(i)))
        var view = s.view, change: [Float]?
        if look.change.count == n, n > 1 {
            let a = look.change[i], b = look.change[e]
            change = t == 0 || i == e ? a : zip(a, b).map { $0 + ($1 - $0) * t }
            view.glow = 1
        }
        let p = UnsafeMutablePointer<UInt32>.allocate(capacity: s.w * s.h)
        paint.draw(look.grid, look.forms[i], view, to: t > 0 && e > i ? look.forms[e] : nil, t: t, change: change, born: look.born, into: p, s.w, s.h)
        // Das Bild gehört ab hier Core Graphics, das räumt den Speicher auch wieder auf
        guard let d = CGDataProvider(dataInfo: nil, data: p, size: s.w * s.h * 4, releaseData: { _, d, _ in d.deallocate() }) else { p.deallocate(); return nil }
        let bits = CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)
        return CGImage(width: s.w, height: s.h, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: s.w * 4, space: Img.rgb, bitmapInfo: bits, provider: d, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    }
}

extension HoloModel.Look {
    /// Alle Scans auf einem Muster, das Neueste gibt es vor. Rechnet einen Moment, deshalb nicht auf dem Hauptthread aufrufen.
    init(_ maps: [HeadMap], every: Int = 1, gap: Float = 2.2) {
        let now = maps.last ?? HeadMap(), g = HoloGrid(now, every: every, gap: gap)
        self.init(grid: g, forms: maps.map(g.form), peak: maps.map(\.peak).max() ?? 0)
        if maps.count > 1 { change = [.init(repeating: 0, count: g.count)] + maps.dropFirst().map { g.pick(HeadMap.change(maps[0], $0).map(HeadMap.glow)) } }
    }
}

/// Zwei Finger zum Vergrößern
struct HoloPinch: UIGestureRecognizerRepresentable {
    var changed: (Double) -> Void
    var ended: () -> Void

    final class Two: UIPinchGestureRecognizer, UIGestureRecognizerDelegate {
        // Sonst gewinnt manchmal das Rollen der Seite
        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer) -> Bool { true }
    }

    func makeUIGestureRecognizer(context: Context) -> Two {
        let p = Two()
        p.delegate = p
        return p
    }

    func handleUIGestureRecognizerAction(_ recognizer: Two, context: Context) {
        switch recognizer.state {
        case .began, .changed: if recognizer.numberOfTouches > 1 { changed(Double(recognizer.scale)) }
        case .ended, .cancelled, .failed: ended()
        default: break
        }
    }
}
