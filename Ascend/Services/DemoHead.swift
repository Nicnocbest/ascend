import Foundation

/// Nur für Bilder und Tests im Simulator: ein ausgedachter Kopf statt der Kamera.
/// -heads 2: so viele Scans gibt es schon, der letzte ist -ago Tage her. -at 0.5: so steht der Regler, -face 35: so der Kopf. -scan 7.4: Der Scan bleibt nach so vielen Sekunden stehen
@MainActor
final class DemoHead: HeadSource {
    nonisolated static var plays: Bool { Demo.isOn }

    /// Die Scans aus den Beispieldaten, einer pro Monat
    nonisolated static func scans(_ today: Day) -> [HeadScan]? {
        guard let n = Demo.value("-heads").flatMap(Int.init), n > 0 else { return nil }
        let ago = Demo.value("-ago").flatMap(Int.init) ?? 0
        return (0..<n).map { HeadScan(day: today - ago - 31 * (n - 1 - $0), file: "demo-kopf-\($0)") }
    }

    /// Von Scan zu Scan werden die Haare länger
    nonisolated static func map(_ file: String) -> HeadMap? {
        guard Demo.isOn, file.hasPrefix("demo-kopf-"), let k = Float(file.dropFirst(10)) else { return nil }
        return HeadPlay.partly(HeadPlay.person(HeadVault.neutral, later: k * 0.9))
    }

    var news: ((HeadNews) -> Void)?
    private let room = Room()
    private var clock: Task<Void, Never>?

    func start() {
        let stop = Demo.value("-scan").flatMap(Float.init)
        clock = Task {
            await room.build()
            var t: Float = 0, drawn: Float = -1, last = Date()
            // Zum Stehenbleiben spult er vor
            if let stop { while t < stop { t += 0.1; news?(HeadNews(time: t, view: Self.view(t))) } }
            while !Task.isCancelled {
                news?(HeadNews(time: t, view: Self.view(t)))
                if stop == nil ? t - drawn > 0.24 : drawn < 0 {
                    let look = await room.see(from: max(0, drawn), to: t)
                    drawn = t
                    news?(HeadNews(time: t, look: look))
                }
                try? await Task.sleep(for: .milliseconds(40))
                // Der Simulator braucht für manches länger, die Zeit läuft trotzdem weiter
                if stop == nil { t += Float(min(0.3, Date().timeIntervalSince(last))) }
                last = Date()
            }
        }
    }

    func stop() {
        clock?.cancel()
        news = nil
    }

    func finish(_ neutral: HeadMap, onto before: HeadMap?, mirrored: Bool) async -> HeadMap? { await room.map }

    private static func view(_ t: Float) -> (yaw: Float, pitch: Float, roll: Float) {
        let v = HeadPlay.turn(t)
        return (v.yaw, -v.pitch, 0)
    }

    /// Gerechnet wird neben der Oberfläche
    private actor Room {
        private(set) var map = HeadMap()
        private var part = HeadMap(), born = [Float](repeating: 0, count: HeadMap.count), ways: [P3] = [], grid: HoloGrid?

        func build() {
            map = HeadPlay.partly(HeadPlay.person(HeadVault.neutral))
            grid = HoloGrid(map, every: 2, gap: 3)
            ways = (0..<HeadMap.count).map { map.seen[$0] > 0 ? map.normal($0 / HeadMap.cols, $0 % HeadMap.cols) ?? P3(0, 0, -1) : P3(0, 0, -1) }
        }

        /// Was in dieser Zeit zur Kamera zeigte, ist gescannt
        func see(from: Float, to: Float) -> HoloModel.Look? {
            for t in stride(from: from, through: to, by: 0.2) + [to] {
                let v = HeadPlay.turn(t), eye = HeadPose(yaw: v.yaw, pitch: v.pitch).inverse.turned(P3(0, 0, 1))
                for k in 0..<HeadMap.count where born[k] == 0 && ways[k].dot(eye) > 0.42 { (part.r[k], born[k]) = (map.r[k], max(0.001, t)) }
            }
            guard let g = grid else { return nil }
            let l = g.live(part, born)
            return HoloModel.Look(grid: g, forms: [l.form], born: l.born)
        }
    }
}
