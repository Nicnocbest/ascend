import CoreGraphics
import Foundation
import UIKit

/// Beispieldaten für die Screenshots im Simulator. Auf dem iPhone immer aus.
enum Demo {
    static let isOn: Bool = {
        #if targetEnvironment(simulator)
        return ProcessInfo.processInfo.arguments.contains("-demo")
        #else
        return false
        #endif
    }()

    static func value(_ key: String) -> String? {
        let a = ProcessInfo.processInfo.arguments
        guard isOn, let i = a.lastIndex(of: key), i + 1 < a.count else { return nil }
        return a[i + 1]
    }

    /// Fester Tag für die Bilder, damit immer das Gleiche ansteht
    static var today: Day? { value("-today").flatMap { Day(iso: $0) } }

    /// Feste Uhrzeit für die Bilder, auf dem iPhone immer die echte
    static var now: Date {
        guard let d = today else { return Date() }
        return Calendar.current.date(bySettingHour: value("-hour").flatMap(Int.init) ?? 8, minute: 0, second: 0, of: d.date) ?? Date()
    }

    private struct Rng: RandomNumberGenerator {
        var s: UInt64
        mutating func next() -> UInt64 {
            s = s &* 6364136223846793005 &+ 1442695040888963407
            let x = (s ^ (s >> 33)) &* 0xff51afd7ed558ccd
            return x ^ (x >> 29)
        }
    }

    static func data(today: Day) -> AppData {
        if value("-fresh") != nil {
            var d = AppData(startDay: today)
            d.settings.onboarded = value("-fresh") != "onboarding"
            return d
        }
        var g = Rng(s: 11)
        func n(_ s: Double) -> Double { (0..<6).reduce(0) { a, _ in a + Double.random(in: -1...1, using: &g) } / 2.45 * s }
        // Je nach Länge steht der Block in einer anderen Woche
        let span = Int(value("-days") ?? "48") ?? 48, start = today - span
        var d = AppData(startDay: start)
        d.goalDay = today + (Int(value("-left") ?? "160") ?? 160)
        d.height = 174
        d.heightDay = today - 12
        for i in 0..<70 where [4, 5].contains((start + i).weekday) { d.placeFor[(start + i).iso] = .dad }
        if value("-ask") == nil { d.dadWeek = today.weekStart }
        if value("-both") != nil { d.week[today.weekday] = .both }
        if value("-remind") != nil { d.settings.morningReminder = true }
        d.settings.onboarded = true
        d.settings.lastCut = today - 34
        d.settings.modCut = today + 29
        d.settings.neckCut = today - 5
        // -cut 4: noch vier Tage bis zum Mod Cut
        if let k = value("-cut").flatMap(Int.init) {
            d.settings.modCut = today + k
            d.settings.lastCut = today + k - 63
            d.settings.neckCut = today + k - 34
            d.settings.cutBooked = today + k - 13
        }
        if value("-care") != "none" { d.care = Care(from: today - 20, serumFrom: today - 9) }
        for i in 0...150 {
            let sick = value("-sick") != nil && i < 2
            var h = HealthDay(sleep: 7.5 + n(0.7), restingHR: (57 + n(1.6) + (sick ? 11 : 0)).rounded(), respiration: 15.2 + n(0.4) + (sick ? 1.6 : 0), hrv: nil, steps: 9000 + n(2500))
            // Am Wochenende wird es später. Eigene Formel statt n, sonst wären alle anderen Beispielwerte verschoben.
            let s = h.sleep ?? 7.5, late = (today - i).weekday >= 5 ? 1.6 : 0, wobble = sin(Double(i) * 2.3) * 0.35
            h.wake = 6.9 + late + wobble
            h.awake = 0.45 + abs(wobble) * 0.6
            h.bed = 6.9 + late + wobble - s - (h.awake ?? 0)
            h.deep = s * (0.18 + 0.03 * cos(Double(i) * 1.7))
            h.rem = s * (0.23 + 0.03 * sin(Double(i) * 1.1))
            d.health[(today - i).iso] = h
        }
        d.faces.append(FaceEntry(day: Day(2025, 3, 9), angle: .front, guided: false, file: "demo-0", metrics: FaceMetrics(eyes: 9.4, skin: 2.9)))
        for i in 0...span {
            let t = Double(i) / Double(span)
            let day = start + i
            if i % 9 != 5, i < span || value("-done") != nil {
                d.faces.append(FaceEntry(day: day, angle: .front, guided: true, file: "demo-\(i + 1)",
                                         metrics: FaceMetrics(eyes: 9 - 2.2 * t + n(0.5), skin: 2.7 - 0.55 * t + n(0.12), hair: 2.2 + 2.1 * t + n(0.1))))
                d.checks[day.iso] = DayChecks(creatine: i % 11 != 3)
                if Ascent.cares(d, day), i % 7 != 2 { d.checks[day.iso]?.care = [.morning] }
            }
            if i == span, value("-done") == nil { break }
            let p = Planner.plan(d, on: day, today: day)
            if let f = p.focus, i % 13 != 6, day < today || value("-done") != nil {
                var logs: [ExerciseLog] = []
                let list = Planner.exercises(d, f, p.place)
                let doses = Dosing.doses(d, list, form: Readiness.of(d, on: day).form, phase: Block.phase(d, on: day))
                for (e, q) in zip(list, doses) {
                    let s = d.state(e.id)
                    let ok = Double.random(in: 0..<1, using: &g) < 0.8
                    var l = ExerciseLog(id: e.id, target: s.target, sets: (0..<q.sets).map { SetLog(reps: ok ? s.target : max(e.lo, s.target - $0), load: q.load, level: s.level) })
                    if q.light { l.light = true }
                    if q.sets != e.sets { l.planned = q.sets }
                    logs.append(l)
                    d.states[e.id] = Progression.next(e, s, l).state
                }
                d.sessions.append(Session(day: day, focus: f, place: p.place, minutes: 41, logs: logs, light: doses.contains(where: \.light) ? true : nil))
            }
            if Ascent.full(d, day) { d.checks[day.iso]?.star = true }
        }
        // -sides 1: ab dem 24.12.2026 beide Seiten, danach jeden Sonntag. Heute nur mit -done.
        if value("-sides") != nil, today >= Story.sides {
            let last = value("-done") != nil ? today : today - 1
            for (i, day) in stride(from: Story.sides.index, through: last.index, by: 1).map(Day.init(index:)).filter({ $0 == Story.sides || $0.weekday == 6 }).enumerated() {
                for a in [Angle.left, .right] { d.faces.append(FaceEntry(day: day, angle: a, guided: true, file: "demo-\(a.rawValue)-\(4 * i)")) }
            }
        }
        // So viele Nächte sind bekannt, zum Beispiel am ersten Morgen nur eine
        if let n = value("-nights").flatMap(Int.init) { d.health = d.health.filter { (Day(iso: $0.key) ?? today) > today - n } }
        if value("-night") == "none" { d.health[today.iso] = nil }
        if let h = value("-night").flatMap(Double.init) {
            var n = d.health[today.iso] ?? HealthDay()
            n.sleep = h
            n.restingHR = h < 6 ? 61 : 56
            n.bed = (n.wake ?? 7) - h - 0.4
            n.deep = h * 0.18
            n.rem = h * 0.22
            d.health[today.iso] = n
        }
        posture(&d, today)
        // So viele Tage schon krank gemeldet
        if let n = value("-ill").flatMap(Int.init) { Sick.start(&d, from: today - n) }
        for (k, day) in [today - 47, today - 33, today - 19, today - 5].enumerated() {
            let t = Double(k)
            d.bodies.append(BodyEntry(day: day, height: 174, metrics: BodyMetrics(shoulders: 41.8 + 0.42 * t, chest: 28.6 + 0.25 * t, chestDepth: 19.4 + 0.2 * t, arm: 8.3 + 0.12 * t),
                                      spread: 0.4, front: outline(41.8 + 0.42 * t, 28.6 + 0.25 * t, 8.3 + 0.12 * t), side: []))
        }
        return d
    }

    /// Spielt die AirPods: -posture good, bent, warn, turn, fit, denied oder none. Auf dem iPhone messen immer die echten.
    @MainActor static var head: HeadSensor? {
        guard isOn else { return nil }
        let way = value("-posture") ?? "none"
        return FakeHead(denied: way == "denied") { t in
            let shake = 0.8 * sin(t * 1.7) + 0.4 * sin(t * 4.1)
            switch way {
            case "good": return 3 + shake
            case "bent", "warn": return (t < 1 ? 3 : 27) + shake
            // Acht Sekunden gerade, zehn krumm
            case "turn": return (t.truncatingRemainder(dividingBy: 18) < 8 ? 3 : 29) + shake
            case "fit": return (PostureService.shared.slump ? 31 : 4) + shake
            default: return nil
            }
        }
    }

    /// Haltung der letzten Tage, zum Beispiel -share 0.55. Ohne ist noch nie gemessen worden.
    private static func posture(_ d: inout AppData, _ today: Day) {
        guard let share = value("-share").flatMap(Double.init) else { return }
        d.fit = PostureFit(straight: Vec(z: -1), bent: Vec(y: 0.45, z: -0.89))
        if value("-posture") == "bent" { d.settings.posture = PostureRules(delay: 60) }
        if value("-posture") == "warn" { d.settings.posture = PostureRules(delay: 3) }
        // Am Rückentag soll man das Rudern sehen, dafür ist die Schulter ruhig
        d.states["bench"]?.hold = 0
        for (i, minutes) in [95.0, 140, 0, 60, 175, 120, 80].enumerated() where minutes > 0 {
            let s = min(0.97, max(0.05, share + [0.02, 0.05, 0, -0.04, 0.03, -0.06, -0.02][i]))
            Posture.add(PostureDay(good: minutes * 60 * s, bent: minutes * 60 * (1 - s), warnings: Int(minutes * (1 - s) / 6), best: minutes * 60 * s * 0.4), on: today - i, to: &d)
        }
    }

    /// Ein gezeichneter Umriss in cm, nur für die Vorschau
    static func outline(_ shoulders: Double, _ chest: Double, _ arm: Double) -> [Double] {
        let s = shoulders / 2, c = chest / 2
        let right: [(Double, Double)] = [
            (0, 174), (5, 173), (8.5, 168), (9, 161), (7.5, 154), (6, 150), (6, 147), (10, 144.5), (s - 4, 142.5), (s - 1, 139.5), (s, 134),
            (s + 1.6, 122), (s + 4, 108), (s + 7, 92), (s + 9, 82), (s + 9.5, 76), (s + 6.5, 75), (s + 4, 84), (s + 4 - arm * 0.62, 96),
            (s + 1.5 - arm * 0.75, 110), (c + 1.2, 124), (c + 0.4, 129), (c, 120), (c - 2.4, 108), (c - 1.6, 98), (c + 0.8, 90), (c + 1.6, 80),
            (c, 62), (c - 2.6, 48), (c - 2.2, 38), (c - 5, 16), (c - 5.4, 5), (c - 3, 0), (3.4, 0), (4, 14), (3.2, 40), (2.4, 60), (0.4, 80),
        ]
        let left = right.dropFirst().dropLast().reversed().map { (-$0.0, $0.1) }
        return (right + left).flatMap { [$0.0, $0.1] }
    }

    /// Solange `SkinTips` zu den Beispieldaten nichts sagt
    static var tips: [SkinTip] {
        guard value("-skin") != nil else { return [] }
        return [
            SkinTip(id: "demo-wash", title: "Lauwarm waschen", text: "Morgens und abends mit den Fingerspitzen, nicht schrubben."),
            SkinTip(id: "demo-hands", title: "Finger weg", text: "Drückst du daran, wird es röter und bleibt länger."),
            SkinTip(id: "demo-water", title: "Heute lieber Wasser statt Cola", text: "Bei manchen macht viel Zucker mehr Pickel. Sicher belegt ist es nicht."),
        ]
    }

    /// Gezeichnetes Gesicht statt eines echten Fotos: "demo-12" von vorne, "demo-left-12" von der Seite
    static func portrait(_ file: String) -> UIImage? {
        for a in [Angle.left, .right] where file.hasPrefix("demo-\(a.rawValue)-") { return profile(Int(file.split(separator: "-").last ?? "") ?? 0, a) }
        guard file.hasPrefix("demo-"), let n = Int(file.dropFirst(5)) else { return nil }
        let t = Double(n) / 62, size = CGSize(width: 1024, height: 1360)
        let f = UIGraphicsImageRendererFormat()
        f.scale = 1
        return UIGraphicsImageRenderer(size: size, format: f).image { r in
            let c = r.cgContext
            func gray(_ w: Double) -> CGColor { UIColor(white: w, alpha: 1).cgColor }
            c.setFillColor(gray(n == 0 ? 0.36 : 0.24)); c.fill(CGRect(origin: .zero, size: size))
            c.setFillColor(gray(0.13)); c.fillEllipse(in: CGRect(x: 92, y: 1080, width: 840, height: 700))
            c.setFillColor(gray(0.62)); c.fill(CGRect(x: 396, y: 900, width: 232, height: 260))
            let h = 20 + 150 * t
            c.setFillColor(gray(0.09)); c.fillEllipse(in: CGRect(x: 190 - h * 0.35, y: 110 - h * 0.25, width: 644 + h * 0.7, height: 640 + h * 1.5))
            c.setFillColor(gray(0.72)); c.fillEllipse(in: CGRect(x: 232, y: 230, width: 560, height: 800))
            c.setFillColor(gray(0.09)); c.fillEllipse(in: CGRect(x: 220, y: 150, width: 584, height: 250 + h * 0.4))
            for x in [352.0, 672.0] {
                c.setFillColor(gray(0.56 + 0.12 * t)); c.fillEllipse(in: CGRect(x: x - 70, y: 580, width: 140, height: 62))
                c.setFillColor(gray(0.93)); c.fillEllipse(in: CGRect(x: x - 58, y: 530, width: 116, height: 60))
                c.setFillColor(gray(0.12)); c.fillEllipse(in: CGRect(x: x - 27, y: 532, width: 54, height: 54))
                c.fill(CGRect(x: x - 76, y: 470, width: 152, height: 20))
            }
            c.setFillColor(gray(0.62)); c.fillEllipse(in: CGRect(x: 468, y: 690, width: 88, height: 60))
            c.setFillColor(gray(0.46)); c.fillEllipse(in: CGRect(x: 420, y: 840, width: 184, height: 46))
        }
    }

    /// Derselbe Kopf wie auf der leeren Karte, nur ausgemalt. Nase und Ohr liegen da, wo die Auswertung sie hinlegt, und die Haare wachsen.
    private static func profile(_ n: Int, _ a: Angle) -> UIImage {
        let t = min(1, Double(n) / 48), size = CGSize(width: 1024, height: 1360), f = UIGraphicsImageRendererFormat()
        f.scale = 1
        return UIGraphicsImageRenderer(size: size, format: f).image { r in
            let c = r.cgContext
            func gray(_ w: Double) -> CGColor { UIColor(white: w, alpha: 1).cgColor }
            func at(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: 686 + 40 * x, y: 606 + 40 * y) }
            func at(_ p: Pt) -> CGPoint { at(p.x, p.y) }
            func bow(_ a: CGPoint, _ b: CGPoint, _ end: CGPoint) { c.addCurve(to: end, control1: a, control2: b) }
            func trace(_ l: Bust.Line, from: Int = 0, bows: Int = 99, start: Bool = true) {
                if start { c.move(to: at(from == 0 ? l.start : l.bows[from - 1].end)) }
                for b in l.bows.dropFirst(from).prefix(bows) { bow(at(b.a), at(b.b), at(b.end)) }
            }
            func fill(_ w: Double, _ draw: () -> Void) { c.setFillColor(gray(w)); c.beginPath(); draw(); c.closePath(); c.fillPath() }
            c.setFillColor(gray(0.24)); c.fill(CGRect(origin: .zero, size: size))
            // Rechts ist dasselbe gespiegelt
            if a == .right { c.translateBy(x: size.width, y: 0); c.scaleBy(x: -1, y: 1) }
            let throat = Bust.piece(.throat), crown = Bust.piece(.crown), thick = 0.5 + 1.9 * t, low = 1.5 + 4.5 * t
            func hair() {
                c.move(to: at(-9.7, -7.2))
                bow(at(-9.6 - 0.8 * thick, -10.5 - 0.6 * thick), at(-6.5, -13.2 - thick), at(-1, -13 - thick))
                bow(at(5.5, -13 - thick), at(9.6 + thick, -9), at(9.5 + thick, -3.6))
            }
            fill(0.09) {
                hair()
                bow(at(9.6 + thick, 0), at(8.6 + 0.6 * thick, 2.6), at(7 + 0.4 * thick, 4 + low))
                c.addLine(to: at(3, 4 + 0.7 * low)); c.addLine(to: at(-4, -6))
            }
            fill(0.62) { trace(throat); trace(crown, start: false); c.addLine(to: at(13.2, 30)); c.addLine(to: at(-2.9, 30)) }
            fill(0.72) { trace(throat, from: 3); trace(crown, bows: 8, start: false); bow(at(5.5, -13), at(7, -3), at(3.4, 1.5)); bow(at(1.4, 6.5), at(-3, 10.2), at(-8.3, 11)) }
            fill(0.13) {
                c.move(to: at(-6.5, 30)); bow(at(-6, 20), at(-4, 17.8), at(-1, 17.5)); bow(at(3, 17.5), at(5, 14.5), at(8, 13.8)); bow(at(14, 15.5), at(18, 18), at(22, 22))
                c.addLine(to: at(22, 40)); c.addLine(to: at(-6.5, 40))
            }
            fill(0.09) {
                hair()
                bow(at(9.6 + thick, 0), at(8.6 + 0.6 * thick, 2.6), at(7 + 0.4 * thick, 4 + 0.6 * low)); bow(at(5, 3.5 + 0.5 * low), at(3.8, 2 + 0.5 * low), at(3.2, 0))
                bow(at(2.8, -3.6), at(0.6, -4), at(-0.6, -3)); bow(at(-1.2, -2), at(-1.2, -0.5 + 0.3 * low), at(-1.6, 0.2 + 0.45 * low))
                bow(at(-2.6, -1.5), at(-3.4, -4.5), at(-6.6, -6)); bow(at(-8, -6.8), at(-9, -7), at(-9.7, -7.2))
            }
            fill(0.66) { trace(Bust.piece(.ear)) }
            c.setLineCap(.round)
            let pens: [(Bust.Piece, Double, Double)] = [(.brow, 0.12, 18), (.lid, 0.12, 9), (.mouth, 0.46, 9), (.shell, 0.5, 7), (.wing, 0.56, 8)]
            for (p, w, wide) in pens {
                c.setStrokeColor(gray(w)); c.setLineWidth(wide); c.beginPath(); trace(Bust.piece(p)); c.strokePath()
            }
            let eye = at(-8.75, -0.95)
            c.setFillColor(gray(0.12)); c.fillEllipse(in: CGRect(x: eye.x - 13, y: eye.y - 13, width: 26, height: 26))
        }
    }
}
