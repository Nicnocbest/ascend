import Foundation

struct ReportLine: Identifiable, Equatable {
    enum Tone: Equatable { case better, neutral, attention }
    var tone: Tone
    var text: String
    var id: String { text }
}

struct WeekReport: Equatable {
    var monday: Day
    var lead: String
    var changed: [ReportLine]
    var next: [ReportLine]
}

enum Report {
    static func average(_ data: AppData, _ days: Range<Int>, from monday: Day, _ key: KeyPath<HealthDay, Double?>) -> Double? {
        let v = days.compactMap { data.health[(monday + $0).iso]?[keyPath: key] }
        return v.count >= 3 ? v.reduce(0, +) / Double(v.count) : nil
    }

    static func week(_ data: AppData, monday: Day, today: Day) -> WeekReport {
        let end = min(monday + 7, today + 1)
        let span = max(0, end - monday)
        let done = data.sessions.filter { $0.day >= monday && $0.day < monday + 7 }.count
        let want = max(done, data.week.filter { $0 == .training }.count)
        let photos = (0..<span).filter { data.hasFace(on: monday + $0) }.count
        let creatine = (0..<span).filter { data.checks[(monday + $0).iso]?.creatine == true }.count

        var lead: String
        if done == 0 {
            lead = today - monday < 6 ? "Diese Woche ist noch kein Training drin." : "Diese Woche war kein Training drin."
        } else if done >= want {
            lead = done == 1 ? "Dein Training diese Woche ist drin." : "Alle \(done) Trainings dieser Woche sind drin."
        } else {
            lead = "\(done) von \(want) Trainings \(done == 1 ? "ist" : "sind") diese Woche drin."
        }
        let extra = [photos > 0 ? "\(photos) \(photos == 1 ? "Foto" : "Fotos")" : nil, creatine > 0 ? "\(creatine) Mal Kreatin" : nil].compactMap { $0 }
        if !extra.isEmpty { lead += " Dazu \(extra.joined(separator: " und "))." }

        var changed: [ReportLine] = []

        // Schlaf
        if let s = average(data, 0..<7, from: monday, \.sleep) {
            let before = average(data, 0..<28, from: monday - 28, \.sleep)
            if let b = before, abs(s - b) >= 0.25 {
                let min = Int((abs(s - b) * 60).rounded())
                changed.append(.init(tone: s > b ? .better : .attention, text: "Du hast im Schnitt \(Num.hours(s)) Stunden geschlafen, \(min) Minuten \(s > b ? "mehr" : "weniger") als sonst."))
            } else {
                changed.append(.init(tone: .neutral, text: "Du hast im Schnitt \(Num.hours(s)) Stunden geschlafen."))
            }
        }
        // Puls
        if let r = average(data, 0..<7, from: monday, \.restingHR), let b = average(data, 0..<28, from: monday - 28, \.restingHR), abs(r - b) >= 1.5 {
            changed.append(.init(tone: r < b ? .better : .attention, text: "Dein Ruhepuls lag bei \(Num.de(r, 0)), sonst bei \(Num.de(b, 0))."))
        }
        // Kraft: diese Woche gegen das Mal davor
        var stronger: [String] = []
        for e in Library.all where e.kind != .hold {
            let p = Strength.series(data, e.id)
            guard let now = p.last(where: { $0.day >= monday && $0.day < monday + 7 }), let old = p.last(where: { $0.day < monday }), old.value > 0 else { continue }
            let c = (now.value / old.value - 1) * 100
            if c >= 1.5 { stronger.append("\(e.name) \(Num.change(c))") }
        }
        if !stronger.isEmpty { changed.append(.init(tone: .better, text: "Stärker als letztes Mal: \(stronger.joined(separator: ", ")).")) }
        // Gesicht seit dem Start
        let front = data.faces(.front)
        if let start = front.first(where: \.guided) {
            for k in FaceTrend.Kind.allCases {
                if let c = FaceTrend.change(k, from: start, faces: front), c.sure {
                    changed.append(.init(tone: c.value > 0 ? .better : .attention, text: "\(k.title): \(c.text), \(c.words)."))
                }
            }
        }
        // Körper
        let b = data.bodiesSorted
        if b.count >= 2, let first = b.first, let last = b.last, last.day >= monday, last.day < monday + 7,
           let c = BodyMeasure.change(first, last, \.shoulders), c.sure {
            changed.append(.init(tone: c.cm > 0 ? .better : .neutral, text: "Schultern: \(Num.change(c.cm, digits: 1, unit: "cm")) seit dem ersten Scan."))
        }

        // Was ansteht
        var next: [ReportLine] = []
        let ahead = Planner.days(data, from: today + 1, count: 7, today: today + 1)
        let list = ahead.compactMap { d in d.focus.map { "\(d.day.shortName) \($0.short)" } }
        if !list.isEmpty { next.append(.init(tone: .neutral, text: "Training: \(list.joined(separator: ", ")).")) }
        let scan = data.nextBodyScan(from: today)
        if scan - today <= 7 { next.append(.init(tone: .neutral, text: scan == today ? "Heute ist ein Körper-Scan dran." : "Körper-Scan am \(scan.longName).")) }
        for e in Library.all {
            let s = data.state(e.id)
            if e.kind == .weight, s.target == e.hi, data.sessions.contains(where: { $0.logs.contains { $0.id == e.id } }) {
                next.append(.init(tone: .better, text: "\(e.name): Noch einmal \(e.sets) × \(e.hi), dann \(Progression.loadText(e, s.load + e.step))."))
            }
        }
        if let h = data.heightDay, today - h >= 28 {
            next.append(.init(tone: .attention, text: "Miss dich kurz neu. Du wächst noch, und deine Größe ist der Maßstab für den Körper-Scan."))
        }
        let left = data.goalDay - today
        if left > 0 { next.append(.init(tone: .neutral, text: "Noch \(left) Tage bis zum \(data.goalDay.dayMonth).")) }
        return WeekReport(monday: monday, lead: lead, changed: changed, next: next)
    }
}
