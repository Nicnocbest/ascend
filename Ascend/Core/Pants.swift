import Foundation

// MARK: Hose

/// Erkennt eine Hose im Kamerabild. Apples Vision macht aus jedem Bild 768 Zahlen, und gelernt ist nur, wie sehr jede davon für eine Hose spricht.
/// Das Gelernte kommt aus freien Bildern, nicht aus deinen.
struct PantsModel {
    var weights: [Float]
    var bias: Float

    /// So viele Zahlen macht Vision aus einem Bild
    static let size = 768
    /// Größer zählt keine davon. Beim Lernen waren sie genauso gedeckelt.
    static let cap: Float = 0.25

    /// Erst die Gewichte, dann der Achsenabschnitt, alles Float32 little endian. nil heißt: Damit lässt sich nichts erkennen.
    static func load(_ data: Data) -> PantsModel? {
        guard data.count == (size + 1) * 4 else { return nil }
        let v = data.withUnsafeBytes { raw in (0...size).map { Float(bitPattern: UInt32(littleEndian: raw.loadUnaligned(fromByteOffset: $0 * 4, as: UInt32.self))) } }
        // Lauter Nullen hielten alles für eine Hose oder gar nichts
        guard v.allSatisfy(\.isFinite), v.dropLast().contains(where: { $0 != 0 }) else { return nil }
        return PantsModel(weights: Array(v.dropLast()), bias: v[size])
    }

    /// Über 0 heißt Hose. nil: Diese Zahlen passen nicht dazu
    func score(_ look: [Float]) -> Double? {
        guard look.count == weights.count, look.allSatisfy(\.isFinite) else { return nil }
        var sum = Double(bias)
        for i in look.indices { sum += Double(max(-Self.cap, min(Self.cap, look[i]))) * Double(weights[i]) }
        return sum.isFinite ? sum : nil
    }
}

/// Wie sicher gerade eine Hose im Bild ist. Gut eine Sekunde am Stück reicht. Ein Aussetzer wirft etwas zurück, aber nicht alles.
struct PantsWatch {
    /// 0 bis 1: So voll ist der Rahmen
    var sure: Double { min(1, held / need) }

    /// So viele Sekunden sind zusammen, und so viele braucht es
    private var held = 0.0
    private var need = 1.2
    private var last: Double?
    /// So weit war es gekommen, bevor es wieder zurückging
    private var top = 0.0

    /// Ein Bild ohne Hose nimmt so viel weg, wie so viele mit Hose bringen. So kommt nur an, was fast immer nach Hose aussieht.
    private static let toll = 3.0
    /// Länger zählt ein einzelnes Bild nie, auch wenn das nächste auf sich warten lässt
    private static let step = 0.2

    /// true: Das ist eine Hose
    mutating func add(_ score: Double, at t: Double) -> Bool {
        guard sure < 1 else { return true }
        let dt = min(Self.step, max(0, t - (last ?? t)))
        last = t
        if score > 0 {
            held = min(need, held + dt)
            top = max(top, held)
        } else {
            held = max(0, held - dt * Self.toll)
            // Eine Decke, die immer wieder kurz wie eine Hose aussieht, hat es mit jedem Mal schwerer
            if held == 0, top > 0.25 { need = min(2, need + 0.4) }
            if held == 0 { top = 0 }
        }
        return sure >= 1
    }
}

// MARK: Bild

enum ScanFrame {
    /// Darunter (0 bis 255) ist das Bild zu dunkel, um etwas zu erkennen
    static let dim = 26.0
    /// Und darunter ist es praktisch schwarz: Die Kamera liegt auf der Decke oder ist zugehalten
    static let black = 9.0

    /// Welcher Teil vom Kamerabild zu sehen ist, wenn es ein Feld ganz füllt, 0 bis 1. Beide Seitenverhältnisse sind Breite durch Höhe.
    /// Geprüft wird nur das. Sonst zählt eine Hose, die gar nicht zu sehen ist.
    static func seen(image: Double, box: Double) -> CGRect {
        guard image > 0, box > 0, image.isFinite, box.isFinite else { return CGRect(x: 0, y: 0, width: 1, height: 1) }
        let w = min(1, box / image), h = min(1, image / box)
        return CGRect(x: (1 - w) / 2, y: (1 - h) / 2, width: w, height: h)
    }

    /// Ist der Strichcode dort, wo du hinzielst? Sonst zählte schon das Paket, an dem du auf dem Weg ins Bad vorbeigehst.
    /// Seine Mitte im Bild, 0 bis 1, x längs und y quer zum aufrechten iPhone
    static func aimed(_ x: Double, _ y: Double) -> Bool { abs(x - 0.5) < 0.25 && abs(y - 0.5) < 0.35 }
}

// MARK: Strichcode

enum BarCode {
    /// Derselbe Code? Bei UPC-A fehlt vorne nur die Null, die dieselbe Packung als EAN-13 hat.
    static func same(_ a: String, _ b: String) -> Bool {
        let a = plain(a), b = plain(b)
        return !a.isEmpty && a == b
    }

    /// Nummern von Waren auf 14 Stellen aufgefüllt, alles andere so, wie es ist
    private static func plain(_ s: String) -> String {
        let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
        guard (12...14).contains(t.count), t.utf8.allSatisfy({ (48...57).contains($0) }) else { return t }
        return String(repeating: "0", count: 14 - t.count) + t
    }

    /// Wie weit die Kamera heranholen muss. Scharf stellt sie erst ab einem gewissen Abstand, und von da aus ist ein kleiner Strichcode sonst winzig.
    /// nearest: Millimeter, −1 heißt unbekannt. field: Blickwinkel über die lange Seite in Grad. ratio: kurze durch lange Seite vom Bild.
    static func zoom(nearest: Int, field: Double, ratio: Double, most: Double) -> Double {
        // Mit etwas Luft, denn genau an der Grenze wackelt die Schärfe
        let away = (nearest > 0 ? Double(nearest) : 200) * 1.15
        let angle = (20...150).contains(field) ? field : 67, side = (0.3...1).contains(ratio) ? ratio : 0.5625
        let wide = 2 * away * tan(angle * .pi / 360) * side
        return max(1, min(wide / view, 4, most))
    }

    /// So viele Millimeter sollen dann quer im Bild sein. Ein kleiner Strichcode ist 30 breit und füllt damit gut die Hälfte.
    private static let view = 58.0
}

/// Glaubt einen Strichcode erst, wenn er zweimal hintereinander gelesen wurde
struct CodeWatch {
    /// Der wird gesucht. nil heißt: irgendeiner
    var want: String?
    private var last: [String] = []
    private var at = -Double.infinity

    init(want: String? = nil) { self.want = want }

    /// Alle, die gerade zu lesen sind, die von Waren zuerst. Dazwischen darf es kurz nichts zu lesen geben, das kommt bei jedem Wackeln vor.
    mutating func add(_ seen: [String], at t: Double) -> String? {
        guard !seen.isEmpty else { return nil }
        let before = t - at < 1.5 ? last : []
        (last, at) = (seen, t)
        let twice = seen.filter { c in before.contains { BarCode.same($0, c) } }
        // Stehen mehrere auf der Flasche, zählt der gesuchte
        if let want, let hit = twice.first(where: { BarCode.same($0, want) }) { return hit }
        return twice.first
    }
}

// MARK: In der Hand

/// Hast du das iPhone in der Hand, oder liegt es? Zählt, wie viel Grad es pro Sekunde kippt.
/// Dafür zählt nur, wo unten ist. Das ändert sich beim Vibrieren nicht, sonst hielte der Wecker sich selbst für dich.
struct HandWatch {
    /// Grad pro Sekunde, über gut eine Sekunde gemittelt
    private(set) var pace = 0.0
    private var last: Vec?
    private var at = 0.0

    /// Auf der Matratze sind es fast null, auf dem Bauch hebt der Atem es um zwei oder drei. Beim Gehen sind es zehn und mehr.
    private static let least = 5.0
    private static let memory = 1.5

    /// down: wohin die Schwerkraft zeigt. true: Es bewegt sich gerade
    mutating func add(_ down: Vec, at t: Double) -> Bool {
        let g = down.unit, dt = t - at
        defer { (last, at) = (g, t) }
        // Nach einer Pause fängt es neu an
        guard let l = last, dt > 0, dt < 1 else { pace = 0; return false }
        let turn = atan2(l.cross(g).length, l * g) * 180 / .pi
        pace += (turn / dt - pace) * (1 - exp(-dt / Self.memory))
        return pace > Self.least
    }
}
