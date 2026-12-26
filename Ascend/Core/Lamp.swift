import Foundation

/// Eine WiZ-Lampe im WLAN. Ascend spricht direkt mit ihr, ohne Internet und ohne die WiZ-App.
struct Lamp: Codable, Equatable, Identifiable {
    enum Kind: String, Codable {
        /// Farben, Weiß von warm bis kalt, nur heller und dunkler, Steckdose
        case color, white, dim, plug
    }

    /// Kennung vom Hersteller. Sie bleibt, auch wenn der Router eine neue Adresse vergibt.
    var mac: String
    var host: String
    var kind: Kind
    /// Wärmstes und kältestes Weiß in Kelvin
    var warm: Int? = nil
    var cold: Int? = nil

    var id: String { mac }
}

/// Was eine Lampe zeigen soll. Helligkeit in Prozent, unter 10 geht bei WiZ nicht.
enum Glow: Equatable {
    case off
    case white(Int, Int)
    case color(Int, Int, Int, Int)

    /// Tageslicht, so hell es geht
    static let day = Glow.white(6500, 100)

    /// Hell genug, dass auch eine Steckdose angeht
    var bright: Bool {
        switch self {
        case .off: return false
        case let .white(_, p), let .color(_, _, _, p): return p >= 60
        }
    }
}

/// Die Sprache der WiZ-Lampen: kleine JSON-Nachrichten über UDP. Der Hersteller beschreibt sie nicht, sie ist aber gut bekannt.
enum Wiz {
    static let port: UInt16 = 38899

    static let state = ask("getPilot"), who = ask("getSystemConfig"), model = ask("getModelConfig"), user = ask("getUserConfig")

    private static func ask(_ method: String) -> String { #"{"method":"\#(method)","params":{}}"# }

    /// nil heißt: Das kann diese Lampe nicht, dann bleibt sie, wie sie ist
    static func set(_ g: Glow, _ l: Lamp) -> String? {
        func out(_ p: String) -> String { #"{"method":"setPilot","params":{\#(p)}}"# }
        func light(_ p: Int) -> String { #""dimming":\#(min(100, max(10, p)))"# }
        switch g {
        case .off: return out(#""state":false"#)
        case let .white(k, p):
            switch l.kind {
            case .plug: return g.bright ? out(#""state":true"#) : nil
            case .dim: return out(#""state":true,"# + light(p))
            case .white, .color: return out(#""state":true,"temp":\#(min(l.cold ?? 5000, max(l.warm ?? 2700, k))),"# + light(p))
            }
        case let .color(r, gr, b, p):
            guard l.kind == .color else { return set(.white(1000, p), l) }
            // Ohne die Nullen mischt sie das alte Weiß noch dazu
            return out(#""state":true,"r":\#(r),"g":\#(gr),"b":\#(b),"c":0,"w":0,"# + light(p))
        }
    }

    /// Was zurückkommt. Je nach Frage steht etwas anderes drin.
    struct Reply: Equatable {
        var method: String
        var mac: String?
        var on: Bool?
        var dimming: Int?
        var module: String?
        var warm: Int?
        var cold: Int?
        var ok = false
        /// -32602 auf einen Befehl: Die Lampe nimmt nur Befehle an, die mit dem Schlüssel aus der WiZ-App unterschrieben sind
        var error: Int?
    }

    static func read(_ d: Data) -> Reply? {
        guard let j = (try? JSONSerialization.jsonObject(with: d)) as? [String: Any], let method = j["method"] as? String else { return nil }
        var r = Reply(method: method)
        if let e = j["error"] as? [String: Any] { r.error = (e["code"] as? NSNumber)?.intValue ?? 0 }
        guard let v = j["result"] as? [String: Any] else { return r }
        func number(_ k: String) -> Int? { (v[k] as? NSNumber)?.intValue }
        r.mac = v["mac"] as? String
        // Manche schicken 1 und 0 statt true und false
        r.on = (v["state"] as? NSNumber)?.boolValue
        r.dimming = number("dimming")
        r.module = v["moduleName"] as? String
        r.ok = (v["success"] as? NSNumber)?.boolValue ?? false
        for k in ["cctRange", "extRange", "whiteRange"] {
            guard let l = (v[k] as? [Any])?.compactMap({ ($0 as? NSNumber)?.intValue }), let a = l.min(), let b = l.max(), a > 500 else { continue }
            (r.warm, r.cold) = (a, b)
            break
        }
        return r
    }

    /// "ESP01_SHRGB1C_31" kann Farben, "ESP21_SHTW_01" nur Weiß. nil: keine Lampe, zum Beispiel ein Schalter oder Bewegungsmelder
    static func kind(_ module: String?) -> Lamp.Kind? {
        // Ganz alte sagen nichts über sich, die können aber alle heller und dunkler
        guard let m = module?.uppercased() else { return .dim }
        if m.contains("RGB") { return .color }
        if m.contains("TW") { return .white }
        if m.contains("SOCKET") || m.contains("PLUG") { return .plug }
        if ["SWITCH", "SENSOR", "PIR", "REMOTE"].contains(where: m.contains) { return nil }
        return .dim
    }

    /// Alle anderen Adressen im selben WLAN. In großen Netzen nur die rund um die eigene, sonst dauert es ewig.
    static func neighbors(_ ip: String, _ mask: String) -> [String] {
        func number(_ s: String) -> UInt32? {
            let p = s.split(separator: ".", omittingEmptySubsequences: false).map { UInt32($0) }
            guard p.count == 4, p.allSatisfy({ $0 != nil && $0! < 256 }) else { return nil }
            return p.reduce(0) { $0 << 8 | $1! }
        }
        guard let me = number(ip), let m = number(mask) else { return [] }
        let wide = m | 0xFFFF_FF00, net = me & wide, last = net | ~wide
        guard last - net > 1 else { return [] }
        var out: [String] = []
        for n in net + 1 ..< last where n != me {
            let a = n >> 24, b = (n >> 16) & 255, c = (n >> 8) & 255, d = n & 255
            out.append("\(a).\(b).\(c).\(d)")
        }
        return out
    }
}

/// Die Lampe geht auf wie die Sonne: erst ein dunkles Rot, dann Orange, dann warmes Weiß und am Ende Tageslicht
enum LampDawn {
    /// So viele Minuten vor dem Wecker fängt sie an
    static let minutes = 20.0
    /// So oft wird sie ein Stück heller, in Sekunden
    static let step = 15.0

    /// p von 0 bis 1, 1 ist der Moment, in dem es klingelt
    static func glow(_ p: Double) -> Glow {
        let p = min(1, max(0, p))
        func mix(_ a: Double, _ b: Double, _ from: Double, _ to: Double) -> Int { Int((a + (b - a) * min(1, max(0, (p - from) / (to - from)))).rounded()) }
        // Das Auge merkt am Anfang jede Stufe, am Ende kaum noch. Deshalb steigt die Helligkeit erst langsam.
        let light = Int((10 + 90 * pow(p, 1.8)).rounded())
        if p < 0.55 { return .color(255, mix(10, 120, 0, 0.55), mix(0, 30, 0.2, 0.55), light) }
        return .white(p < 0.8 ? mix(2200, 3200, 0.55, 0.8) : mix(3200, 6500, 0.8, 1), light)
    }

    /// Wo die Sonne gerade steht. nil: Es ist noch zu früh oder schon vorbei
    static func progress(_ now: Date, _ ring: Date) -> Double? {
        let left = ring.timeIntervalSince(now)
        return left > 0 && left <= minutes * 60 ? 1 - left / (minutes * 60) : nil
    }
}
