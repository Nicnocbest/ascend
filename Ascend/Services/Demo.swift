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

    /// Bei den Bildern bleibt alles stumm. Mit -audio läuft der Ton wie auf dem iPhone, damit sich der Hintergrund testen lässt.
    static var hears: Bool { !isOn || value("-audio") != nil }

    /// Was die Suche im WLAN in den Bildern findet
    static let lamps = [Bulb(mac: "a8bb50c4e1f2", host: "192.168.1.20", kind: .color, warm: 2200, cold: 6500), Bulb(mac: "a8bb50c4e2a7", host: "192.168.1.21", kind: .white, warm: 2700, cold: 6500)]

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
        if value("-papa") != nil { d.placeFor[today.iso] = .dad }
        if value("-ask") == nil { d.dadWeek = today.weekStart }
        if value("-both") != nil { d.week[today.weekday] = .both }
        if value("-remind") != nil { d.settings.morningReminder = true }
        // -ring 100: Der Wecker klingelt heute zur vollen Minute, frühestens in 100 Sekunden
        if let s = value("-ring").flatMap(Double.init) {
            let at = Date().addingTimeInterval(s + 59), c = Calendar.current.dateComponents([.hour, .minute], from: at)
            d.settings.wake = Wake(work: false, once: .init(day: Day(at), hour: Double(c.hour ?? 0) + Double(c.minute ?? 0) / 60))
        }
        if value("-coach") != nil { d.settings.coach = true }
        // -wake on: Wecker an, school: nur an Schultagen, once: morgen anders
        if let v = value("-wake") {
            (d.settings.wake, d.settings.wakeWork, d.settings.wakeFree) = (Wake(free: v != "school"), 6.5, 9)
            if v == "once" { d.settings.wake?.once = .init(day: today + 1, hour: 5.75) }
        }
        // -task 10: erst nach zehn Liegestützen ist Ruhe, -task bed oder math: die anderen Aufgaben
        if let v = value("-task") {
            d.settings.wake = d.settings.wake ?? Wake()
            d.settings.wake?.job = Wake.Job(rawValue: v) ?? .push
            d.settings.wake?.goal = Int(v)
            // -code 4012345678901: Dieser Reiniger ist schon gemerkt
            d.settings.wake?.code = value("-code")
        }
        // -lamp on: eine Lampe ist verbunden, silent: sie antwortet nicht
        if value("-lamp") != nil { d.settings.lamps = [lamps[0]] }
        d.settings.onboarded = true
        d.settings.dailyFace = value("-daily") != nil
        // -cut 4: noch vier Tage bis zum fertigen Schnitt, done: heute geschnitten
        if let v = value("-cut") {
            let goal = today + (Int(v) ?? 0)
            d.settings.hairGoal = goal
            d.settings.lastCut = goal - 112
            for i in [66, 38, 10] { ModCut.trimmed(&d.settings, on: goal - i) }
            d.settings.earsChecked = goal - 30
            if v == "done" { d.settings.modDone = today }
        }
        // -front 2027-01-02: Da war der erste Besuch beim Friseur, mit Pony und Stufen
        if let v = value("-front"), let day = Day(iso: v) { ModCut.visit(.front, &d.settings, today: day) }
        // -neck 2027-01-23: An dem Tag wurde der Nacken gekürzt, -rinse 3: drei Schritte vom Waschtag sind abgehakt
        for s in (value("-neck") ?? "").split(separator: ",") { if let day = Day(iso: String(s)) { ModCut.trimmed(&d.settings, on: day) } }
        if let n = value("-rinse").flatMap(Int.init), n > 0 {
            for i in 1...n { ModCut.tick(&d, i, on: today) }
            for i in 1...5 where today.weekday > 0 { ModCut.tick(&d, i, on: today.weekStart) }
        }
        // -poses 1: nur die Startbilder, 2: zwei Monate, due: heute ist es wieder so weit
        if let v = value("-poses") {
            let first = v == "due" ? today - 31 : v == "1" ? today : today - 62
            _ = Poses.begin((0..<6).map { PoseShot(pose: "", day: first, file: "body-\($0)-0", joints: [:], line: figure(0)) }, in: &d)
            if v == "2" { for (i, p) in Poses.list(d).enumerated() { _ = Poses.add(PoseShot(pose: p.id, day: today, file: "body-\(i)-1"), to: &d) } }
        }
        if value("-eaten") != nil {
            let day = Calendar.current.startOfDay(for: now)
            d.eaten = [("3 Eier, 2 Scheiben Brot", 8.0), ("Nudeln mit Hackfleisch", 13.2), ("Banane", 15.5)].map { t, h in Eaten(day: today, at: day.addingTimeInterval(h * 3600), items: FoodText.read(t).bites) }
        }
        if value("-care") != "none" { d.care = Care(from: today - 20, serumFrom: today - 9, teeth: true, rinse: true, floss: true) }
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
                                         metrics: FaceMetrics(eyes: 9 - 2.2 * t + n(0.5), skin: 2.7 - 0.55 * t + n(0.12), hair: 2.2 + 2.1 * t + n(0.1), light: 0.25)))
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
        // -stange 1: Bei Papa liegt eine Langhantel mit Scheiben
        if value("-stange") != nil { d.settings.dadPlates = ["10": 2, "5": 2, "2.5": 2, "1.25": 2] }
        Rack.dad = Rack.half(d.settings.dadPlates ?? [:])
        if value("-salbe") != nil { d.care?.balm = .init(from: today - 3) }
        posture(&d, today)
        // -skin 20: so viele Tage mit Foto von ganz nah, bis heute. Zwischendurch fehlt mal eins.
        if let n = value("-skin").flatMap(Int.init) {
            d.skin = (0..<n).reversed().filter { $0 % 9 != 7 }.map { SkinEntry(day: today - $0, file: "skin-\($0)", scan: scan($0)) }
            if n > 3 { d.checks[(today - 1).iso, default: DayChecks()].habits = [.sweet] }
        }
        // So viele Tage schon krank gemeldet
        if let n = value("-ill").flatMap(Int.init) { Sick.start(&d, from: today - n) }
        for (k, day) in [today - 47, today - 33, today - 19, today - 5].enumerated() {
            let t = Double(k)
            d.bodies.append(BodyEntry(day: day, height: 174, metrics: BodyMetrics(shoulders: 41.8 + 0.42 * t, chest: 28.6 + 0.25 * t, chestDepth: 19.4 + 0.2 * t, arm: 8.3 + 0.12 * t),
                                      spread: 0.4, front: outline(41.8 + 0.42 * t, 28.6 + 0.25 * t, 8.3 + 0.12 * t), side: []))
        }
        if value("-feast") != nil { d.feats = feats(d, today) }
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

    /// Gezeichnete Figur für die Körperbilder, in Bildhöhen. n: 0 Start, 1 später
    private static func figure(_ n: Int) -> [Double] {
        let k = Double(n), o: [Double] = outline(41 + 2.5 * k, 28 + 1.5 * k, 8 + k)
        var out: [Double] = []
        for i in stride(from: 0, to: o.count - 1, by: 2) {
            out.append(0.375 + o[i] / 190)
            out.append(0.96 - o[i + 1] / 196)
        }
        return out
    }

    private static func body(_ n: Int) -> UIImage {
        let size = CGSize(width: 900, height: 1200), f = UIGraphicsImageRendererFormat()
        f.scale = 1
        return UIGraphicsImageRenderer(size: size, format: f).image { r in
            let c = r.cgContext, l = figure(n)
            c.setFillColor(UIColor(white: n == 0 ? 0.2 : 0.3, alpha: 1).cgColor)
            c.fill(CGRect(origin: .zero, size: size))
            var dots: [CGPoint] = []
            for i in stride(from: 0, to: l.count - 1, by: 2) { dots.append(CGPoint(x: l[i] * 1200, y: l[i + 1] * 1200)) }
            c.addLines(between: dots)
            c.closePath()
            c.setFillColor(UIColor(white: n == 0 ? 0.55 : 0.75, alpha: 1).cgColor)
            c.fillPath()
        }
    }

    /// Mitesser auf der Stirn, gut verteilt und nicht dort, wo Haare, Brauen oder Pickel sind
    private static let forehead: [(Double, Double)] = {
        var out: [(Double, Double)] = [], s: UInt64 = 7
        func next(_ a: Double, _ b: Double) -> Double {
            s = s &* 6364136223846793005 &+ 1442695040888963407
            return a + (b - a) * Double(s >> 40) / Double(1 << 24)
        }
        while out.count < 64 {
            let x = next(250, 950), y = next(150, abs(x - 600) < 80 ? 400 : 258)
            guard ![(446.0, 176.0), (716, 222), (902, 254)].contains(where: { hypot($0.0 - x, $0.1 - y) < 40 }), !out.contains(where: { hypot($0.0 - x, $0.1 - y) < 26 }) else { continue }
            out.append((x, y))
        }
        return out
    }()

    /// Was vor so vielen Tagen auf der Haut zu sehen war. Es wird langsam weniger.
    static func scan(_ age: Int) -> SkinScan {
        let places: [(Double, Double, Double)] = [
            (446, 176, 16), (560, 1296, 18), (988, 936, 17), (244, 986, 14), (716, 222, 12), (322, 838, 12), (742, 1238, 14), (232, 1112, 15), (902, 254, 12),
        ]
        let counts = [3, 4, 4, 5, 4, 5, 6, 5, 7, 6, 8, 7, 6, 7, 8, 7, 9, 8, 7, 8], n = counts[min(age, counts.count - 1)]
        let red = 4.6 + 0.09 * Double(min(age, 40)) + 0.35 * sin(Double(age) * 2.1)
        var s = SkinScan(red: red, zones: ["forehead": red - 0.9, "nose": red + 2.4, "left": red + 0.9, "right": red + 1.1, "chin": red - 0.6], flushed: 0.18)
        func spot(_ k: SkinSpot.Kind, _ x: Double, _ y: Double, _ r: Double) -> SkinSpot { SkinSpot(kind: k, x: x / 1200, y: y / 1520, r: r / 1200, strength: 0.6) }
        s.spots = places.prefix(n).map { spot(.pimple, $0.0, $0.1, $0.2) } + [spot(.patch, 262, 842, 146), spot(.patch, 938, 842, 154)]
        let nose: [(Double, Double)] = [
            (566, 742), (602, 728), (640, 748), (584, 778), (622, 772), (654, 790), (556, 806), (598, 812), (636, 822), (572, 842), (664, 836), (610, 850), (540, 848), (684, 862),
        ]
        s.spots += nose.map { spot(.pore, $0.0, $0.1, 4) } + [(540.0, 1326.0), (628, 1352), (668, 1310)].map { spot(.pore, $0.0, $0.1, 4) }
        // Die meisten auf der Stirn sind kleine helle Huckel, dazwischen ein paar dunkle Punkte
        let left = 24 + Double(min(age, 40)) + 2 * sin(Double(age) * 1.7)
        s.spots += forehead.prefix(Int(left)).enumerated().map { spot($0 % 4 == 3 ? .pore : .bump, $1.0, $1.1, $0 % 4 == 3 ? 4 : 5) }
        (s.forehead, s.version) = (0.86, SkinScan.current)
        return s
    }

    /// Gezeichnetes Gesicht statt eines echten Fotos: "demo-12" von vorne, "demo-left-12" von der Seite
    static func portrait(_ file: String) -> UIImage? {
        if file.hasPrefix("body-") { return body(Int(file.suffix(1)) ?? 0) }
        if file.hasPrefix("skin-") { return close(Int(file.dropFirst(5)) ?? 0) }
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

    /// Gesicht von ganz nah, "skin-0" ist von heute. Pickel, rote Wangen und Mitesser liegen genau da, wo `scan` sie angibt.
    private static func close(_ age: Int) -> UIImage {
        typealias Tint = (Double, Double, Double)
        let scan = scan(age), size = CGSize(width: 1200, height: 1520), f = UIGraphicsImageRendererFormat()
        f.scale = 1
        return UIGraphicsImageRenderer(size: size, format: f).image { r in
            let c = r.cgContext
            let shade: Tint = (0.50, 0.33, 0.28), light: Tint = (1, 0.90, 0.82), blood: Tint = (0.80, 0.26, 0.24), dark: Tint = (0.17, 0.12, 0.11)
            func ink(_ t: Tint, _ a: Double = 1) -> CGColor { UIColor(red: CGFloat(t.0), green: CGFloat(t.1), blue: CGFloat(t.2), alpha: CGFloat(a)).cgColor }
            func oval(_ x: Double, _ y: Double, _ rx: Double, _ ry: Double, _ t: Tint, _ a: Double = 1) {
                c.setFillColor(ink(t, a)); c.fillEllipse(in: CGRect(x: x - rx, y: y - ry, width: 2 * rx, height: 2 * ry))
            }
            /// Weicher Fleck, nach außen durchsichtig
            func glow(_ x: Double, _ y: Double, _ rx: Double, _ ry: Double, _ t: Tint, _ a: Double, _ mid: Double = 0.5) {
                let stops: [CGFloat] = [0, CGFloat(mid), 1], colors = [ink(t, a), ink(t, a * 0.55), ink(t, 0)]
                guard let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors as CFArray, locations: stops) else { return }
                c.saveGState()
                c.translateBy(x: CGFloat(x), y: CGFloat(y))
                c.scaleBy(x: CGFloat(rx), y: CGFloat(ry))
                c.drawRadialGradient(g, startCenter: .zero, startRadius: 0, endCenter: .zero, endRadius: 1, options: [])
                c.restoreGState()
            }
            /// Erst der Startpunkt, dann je Bogen zwei Griffe und das Ende. at: spiegelt für das zweite Auge
            func trace(_ v: [Double], _ at: (Double, Double) -> CGPoint = { CGPoint(x: $0, y: $1) }) {
                c.beginPath()
                c.move(to: at(v[0], v[1]))
                for i in stride(from: 2, to: v.count - 5, by: 6) { c.addCurve(to: at(v[i + 4], v[i + 5]), control1: at(v[i], v[i + 1]), control2: at(v[i + 2], v[i + 3])) }
            }
            func pen(_ t: Tint, _ wide: Double, _ a: Double = 1) { c.setStrokeColor(ink(t, a)); c.setLineWidth(CGFloat(wide)); c.strokePath() }
            let head: [Double] = [
                600, -140, 980, -140, 1136, 120, 1130, 560, 1126, 900, 1050, 1130, 900, 1300, 800, 1410, 700, 1452, 600, 1452,
                500, 1452, 400, 1410, 300, 1300, 150, 1130, 74, 900, 70, 560, 64, 120, 220, -140, 600, -140,
            ]
            // Hintergrund, Hals, Ohren
            c.setFillColor(ink((0.17, 0.17, 0.18))); c.fill(CGRect(origin: .zero, size: size))
            c.setFillColor(ink((0.60, 0.47, 0.41))); c.fill(CGRect(x: 330, y: 1250, width: 540, height: 300))
            for x in [52.0, 1148] { oval(x, 640, 62, 150, (0.70, 0.55, 0.48)) }
            c.saveGState()
            trace(head); c.clip()
            c.setFillColor(ink((0.835, 0.690, 0.610))); c.fill(CGRect(origin: .zero, size: size))
            // Licht und Schatten
            glow(600, 330, 520, 300, light, 0.34); glow(600, 1310, 220, 120, light, 0.22)
            for x in [300.0, 900] { glow(x, 760, 250, 230, light, 0.20) }
            for x in [40.0, 1160] { glow(x, 860, 190, 640, (0.42, 0.27, 0.22), 0.5) }
            glow(600, 1490, 470, 130, (0.42, 0.27, 0.22), 0.45)
            // Rot auf Wangen, Nase und Kinn
            let red = scan.red / 5.2
            for p in scan.spots where p.kind == .patch { glow(p.x * 1200, p.y * 1520, p.r * 1840, p.r * 1690, blood, min(0.85, 0.6 * red), 0.52) }
            glow(600, 836, 150, 170, blood, min(0.7, 0.44 * red)); glow(600, 1330, 170, 90, blood, 0.16 * red)
            // Augenhöhlen und Nase
            for x in [352.0, 848] { glow(x, 520, 210, 120, shade, 0.42) }
            for x in [480.0, 720] { glow(x, 640, 60, 220, shade, 0.30) }
            for x in [466.0, 734] { glow(x, 868, 56, 60, (0.48, 0.26, 0.22), 0.45) }
            glow(600, 650, 46, 230, light, 0.36); glow(600, 832, 70, 56, light, 0.38); glow(600, 930, 150, 40, shade, 0.44)
            for x in [546.0, 654] { oval(x, 906, 34, 15, (0.27, 0.13, 0.11), 0.85) }
            // Mund
            glow(600, 1190, 190, 44, shade, 0.36)
            trace([402, 1084, 480, 1062, 548, 1036, 576, 1040, 590, 1042, 596, 1049, 600, 1049, 604, 1049, 610, 1042, 624, 1040, 652, 1036, 720, 1062, 798, 1084, 720, 1100, 660, 1096, 600, 1096, 540, 1096, 480, 1100, 402, 1084])
            c.setFillColor(ink((0.72, 0.46, 0.41))); c.fillPath()
            trace([402, 1084, 480, 1100, 540, 1096, 600, 1096, 660, 1096, 720, 1100, 798, 1084, 730, 1136, 670, 1152, 600, 1152, 530, 1152, 470, 1136, 402, 1084])
            c.setFillColor(ink((0.78, 0.53, 0.48))); c.fillPath()
            c.setLineCap(.round)
            trace([410, 1084, 480, 1101, 540, 1094, 600, 1097, 660, 1094, 720, 1101, 790, 1084]); pen((0.40, 0.20, 0.18), 7)
            // Augen und Brauen, rechts gespiegelt
            for (x, m) in [(352.0, 1.0), (848.0, -1.0)] {
                func at(_ a: Double, _ b: Double) -> CGPoint { CGPoint(x: x + m * a, y: 500 + b) }
                let lid: [Double] = [-124, 10, -70, -52, 38, -66, 118, 6, 52, 56, -62, 58, -124, 10]
                c.saveGState()
                trace(lid, at); c.clip()
                oval(x, 505, 140, 80, (0.95, 0.93, 0.91)); oval(x, 494, 50, 50, (0.33, 0.24, 0.18)); oval(x, 494, 24, 24, (0.08, 0.06, 0.06)); oval(x + 18, 474, 10, 10, (1, 1, 1), 0.9)
                glow(x, 440, 150, 40, (0.1, 0.05, 0.05), 0.5)
                c.restoreGState()
                trace([-126, 12, -70, -54, 38, -68, 120, 6], at); pen(dark, 13)
                trace([-118, -28, -60, -86, 44, -96, 112, -36], at); pen((0.45, 0.29, 0.25), 6, 0.65)
                trace([-168, -148, -110, -218, 40, -228, 150, -182, 160, -164, 158, -140, 146, -130, 40, -172, -90, -170, -168, -148], at)
                c.setFillColor(ink(dark)); c.fillPath()
            }
            // Pickel und Mitesser
            for p in scan.spots where p.kind == .pimple {
                let x = p.x * 1200, y = p.y * 1520, r = p.r * 1200
                glow(x, y, r * 2.6, r * 2.6, blood, 0.55); glow(x, y, r * 1.25, r * 1.25, (0.72, 0.17, 0.17), 0.95, 0.72); glow(x - r * 0.15, y - r * 0.2, r * 0.5, r * 0.5, light, 0.45)
            }
            for p in scan.spots where p.isClogged {
                let x = p.x * 1200, y = p.y * 1520
                if p.kind == .pore { oval(x, y, 4.2, 4.2, (0.30, 0.18, 0.15), 0.75) } else { glow(x + 2, y + 4, 10, 10, shade, 0.42); glow(x, y, 7, 7, light, 0.85, 0.6) }
            }
            c.restoreGState()
            // Haare
            trace([-10, 470, 10, 430, 30, 390, 60, 330, 120, 220, 230, 110, 350, 82, 470, 54, 600, 114, 740, 88, 860, 66, 970, 86, 1050, 166, 1120, 236, 1160, 330, 1210, 470])
            c.addLine(to: CGPoint(x: 1210, y: -10)); c.addLine(to: CGPoint(x: -10, y: -10)); c.closePath()
            c.setFillColor(ink((0.10, 0.09, 0.09))); c.fillPath()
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
