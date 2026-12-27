import Foundation

/// Was gegen Mitesser hilft. Der Plan fängt von allein an, sobald es viele sind, läuft zwölf Wochen und misst sich an deinen eigenen Fotos.
/// Zwölf Wochen, weil auch die Leitlinie erst dann prüft, ob etwas wirkt.
struct SkinPlan: Equatable {
    struct Step: Identifiable, Equatable {
        var id: String
        var title: String
        var text: String
        /// Studie dazu, Kennung aus `Science`
        var finding: String
    }

    static let weeks = 12
    /// Ab so vielen lohnt sich ein Plan. Ein paar hat fast jeder.
    static let many = 15

    /// Tag des ersten Fotos mit vielen
    var from: Day
    /// 1 bis 12, danach 13
    var week: Int
    /// So viele waren es am Anfang, und so viele sind es jetzt. Je bis zu drei Fotos, damit eins in anderem Licht nichts verfälscht.
    var start: Int
    var now: Int
    /// Fotos, die zählen
    var photos: Int
    /// Wo die meisten sitzen
    var zone: SkinZone?
    var steps: [Step]

    var done: Bool { week > Self.weeks }
    /// Um so viel Prozent weniger als am Anfang
    var less: Int { start > 0 ? Int((Double(start - now) / Double(start) * 100).rounded()) : 0 }

    /// Nur solche Fotos lassen sich vergleichen: scharf, mit freier Stirn und mit derselben Messung
    static func fits(_ s: SkinScan) -> Bool { s.version == SkinScan.current && s.sharp && !s.covered }

    /// nil, solange es nie viele waren
    init?(_ d: AppData, _ today: Day) {
        let all = SkinTrend.entries(d).filter { $0.day <= today && Self.fits($0.scan) }
        guard let first = all.first(where: { $0.scan.clogged >= Self.many }), let last = all.last else { return nil }
        let run = all.filter { $0.day >= first.day }, early = run.filter { $0.day - first.day <= 10 }.prefix(3), late = run.filter { last.day - $0.day <= 10 }.suffix(3)
        func middle(_ l: some Collection<SkinEntry>) -> Int { Int((HealthBaseline.median(l.map { Double($0.scan.clogged) }) ?? 0).rounded()) }
        from = first.day
        week = min(Self.weeks + 1, (today - first.day) / 7 + 1)
        (start, now, photos) = (middle(early), middle(late), run.count)
        let spread = SkinZone.allCases.map { z in (z, last.scan.clogged(z)) }.max { $0.1 < $1.1 }
        zone = spread.flatMap { Double($0.1) >= 0.4 * Double(last.scan.clogged) && $0.1 > 4 ? $0.0 : nil }
        steps = Self.steps(d, today, last.scan)
        // Längst weg und zwölf Wochen vorbei: Dann braucht es keinen Plan mehr
        if done, now < Self.many { return nil }
    }

    // MARK: Schritte

    /// Der Kissenbezug steht einmal pro Woche auf Home und bleibt da, bis du ihn abhakst. nil heißt: nicht dran, true: heute gewechselt
    static func pillow(_ d: AppData, _ today: Day) -> Bool? {
        if d.checks[today.iso]?.pillow == true { return true }
        let done = (1...6).contains { d.checks[(today - $0).iso]?.pillow == true }
        return !done && SkinPlan(d, today)?.steps.contains { $0.id == "pillow" } == true ? false : nil
    }

    private static func steps(_ d: AppData, _ today: Day, _ s: SkinScan) -> [Step] {
        let c = d.care, gel = c?.items.contains(.wash) == true, name = c?.product(.wash), known = gel && name == Care.names[.wash]
        let gentle = SkinTips.sore(d, today) || c?.isMild(today) == true
        let places = [SkinZone.forehead, .nose, .chin].filter { s.clogged($0) > 2 }.map(\.label), at = places.isEmpty ? "Stirn und Nase" : Self.list(places)
        var out = [Step(
            id: "wash", title: gentle || !gel ? "Abends eine Minute waschen" : "Morgens und abends waschen",
            text: "Massier \(gel ? "deinen Reiniger" : "einen Reiniger mit Salicylsäure") auf \(at) ein und spül erst nach einer Minute. "
                + (known || !gel ? "Die Salicylsäure löst, was in den Poren steckt." : "Am besten hilft einer mit Salicylsäure, die löst, was in den Poren steckt.")
                + (CarePlan.peels(d, on: today) ? " An den Abenden mit dem Serum nimmst du nur Wasser." : ""),
            finding: "skin-salicyl")]
        // Auf der Stirn kommt es oft aus den Haaren
        if s.clogged(.forehead) >= 8 {
            out.append(Step(id: "hair", title: "Haare weg von der Stirn", text: "Nachts und beim Training nach hinten. Öl und Stylingprodukte aus den Haaren können genau dort die Poren verstopfen.", finding: "skin-hair"))
            out.append(Step(id: "pillow", title: "Kissenbezug jede Woche wechseln", text: "Daran klebt, was aus den Haaren kommt. Caps und Mützen genauso oft waschen.", finding: "skin-hair"))
        }
        let sweet = (1...7).filter { d.checks[(today - $0).iso]?.habits?.contains(.sweet) == true }.count
        out.append(Step(id: "sweet", title: "Wasser statt Cola",
                        text: (sweet >= 3 ? "An \(sweet) der letzten 7 Tage war es viel Süßes. " : "") + "Süßes und Softdrinks zählen laut der deutschen Leitlinie zu den gesicherten Auslösern.", finding: "skin-diet"))
        out.append(Step(id: "hands", title: "Nicht ausdrücken", text: "Daraus wird schnell ein Pickel oder eine Narbe. Wenn, dann macht das ein Hautarzt oder eine Kosmetikerin.", finding: "skin-guideline"))
        out.append(Step(id: "doctor", title: "Schneller geht es mit Rezept", text: "Frag beim Arzt nach Adapalen, einem Gel für abends. Solche Mittel empfiehlt die Leitlinie gegen Mitesser am stärksten.", finding: "skin-guideline"))
        return out
    }

    /// „Stirn, Nase und Kinn“
    static func list(_ l: [String]) -> String { l.count < 2 ? l.joined() : l.dropLast().joined(separator: ", ") + " und " + l[l.count - 1] }

    // MARK: Worte

    /// „Woche 3 von 12“
    var when: String { done ? "12 Wochen geschafft" : "Woche \(week) von \(Self.weeks)" }

    /// Wo du stehst, in ein, zwei Sätzen
    var status: String {
        let place = zone.map { ", die meisten \($0 == .chin ? "am Kinn" : $0 == .left || $0 == .right ? "auf den Wangen" : "auf der \($0.label)")" } ?? ""
        let half = now * 2 <= start
        if done {
            return half ? "Von etwa \(start) auf \(now). Bleib bei dem, was du machst."
                : "Nach zwölf Wochen sind es \(less >= 10 ? "erst \(less) % weniger" : "etwa so viele wie am Anfang"). Zeig es einem Hautarzt, er hat stärkere Mittel."
        }
        // Am Anfang gibt es noch nichts zu vergleichen
        guard photos >= 4, week > 2 else { return "Etwa \(now) sind es gerade\(place). Das sind verstopfte Poren. Sie sind harmlos, brauchen aber Wochen, bis sie weggehen." }
        if half { return "Von etwa \(start) auf \(now), schon mehr als halbiert. Mach genau so weiter." }
        if less >= 10 { return "Von etwa \(start) auf \(now), das sind \(less) % weniger. Es wirkt, bleib dran." }
        if less <= -15 { return "Gerade etwa \(now), am Anfang waren es \(start). Das schwankt mit dem Licht. Mach dein Foto immer am selben Platz." }
        return week <= 6 ? "Noch etwa so viele wie am Anfang. In den ersten sechs Wochen ist das normal." : "Noch etwa so viele wie am Anfang. Tut sich bis Woche 12 nichts, geh damit zum Hautarzt."
    }
}
