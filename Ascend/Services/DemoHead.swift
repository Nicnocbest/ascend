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
        // -half: nur von vorn gescannt, wie in den ersten Versionen
        let back = Demo.value("-half") == nil
        return (0..<n).map { HeadScan(day: today - ago - 31 * (n - 1 - $0), file: back ? "demo-kopf-\($0)" : "demo-kopf-v\($0)", back: back ? true : nil) }
    }

    /// Von Scan zu Scan werden die Haare länger
    nonisolated static func map(_ file: String) -> HeadMap? {
        guard Demo.isOn, file.hasPrefix("demo-kopf-") else { return nil }
        let rest = file.dropFirst(10), half = rest.hasPrefix("v")
        guard let k = Float(half ? rest.dropFirst() : rest) else { return nil }
        let m = HeadPlay.person(HeadVault.neutral, later: k * 0.9)
        return half ? HeadPlay.partly(m).refilled(HeadVault.neutral) : m
    }

    var news: ((HeadNews) -> Void)?
    private let room = Room()
    private var clock: Task<Void, Never>?
    /// So spät ist es, und wann es um den Kopf herum losging
    private var now: Float = 0, since: Float?
    private var cover = [Float](repeating: 0, count: HeadBuilder.slices)

    func start() {
        let stop = Demo.value("-scan").flatMap(Float.init)
        clock = Task {
            await room.build()
            var t: Float = 0, drawn: Float = -1, last = Date()
            // Zum Stehenbleiben spult er vor
            if let stop { while t < stop { t += 0.1; tell(t) } }
            while !Task.isCancelled {
                tell(t)
                if stop == nil ? t - drawn > 0.24 : drawn < 0 {
                    let look = await room.see(from: max(0, drawn), to: t, round: since)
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

    func goRound() -> Bool {
        since = now
        return true
    }

    func finish(_ neutral: HeadMap, onto before: HeadMap?, mirrored: Bool) async -> HeadMap? { await room.done(cover.reduce(0, +) > Float(cover.count) / 2) }

    private func tell(_ t: Float) {
        now = t
        guard let s = since else {
            let v = HeadPlay.turn(t)
            news?(HeadNews(time: t, view: (v.yaw, -v.pitch, 0)))
            return
        }
        let v = Self.way(t - s)
        for n in cover.indices { cover[n] = max(cover[n], min(1, max(0, (64 - abs(remainder(99 + 6 * Float(n) - v.angle, 360))) / 12))) }
        news?(HeadNews(time: t, place: (v.angle, v.away), cover: cover))
    }

    /// Mit rechts zuerst, und etwas schneller als in echt
    nonisolated private static func way(_ t: Float) -> (angle: Float, high: Float, away: Float) {
        let v = HeadPlay.round(t * 1.5)
        return (-v.angle, v.high, v.away)
    }

    /// Gerechnet wird neben der Oberfläche
    private actor Room {
        private var map = HeadMap(), part = HeadMap(), born = [Float](repeating: 0, count: HeadMap.count), ways: [P3] = [], grid: HoloGrid?

        func build() {
            map = HeadPlay.person(HeadVault.neutral)
            grid = HoloGrid(map, every: 2, gap: 3)
            ways = (0..<HeadMap.count).map { map.r[$0] > 0 ? map.normal($0 / HeadMap.cols, $0 % HeadMap.cols) ?? P3(0, 0, -1) : P3(0, 0, -1) }
        }

        func done(_ all: Bool) -> HeadMap { all ? map : HeadPlay.partly(map).refilled(HeadVault.neutral) }

        /// Was in dieser Zeit zur Kamera zeigte, ist gescannt. round: ab wann es um den Kopf herum ging
        func see(from: Float, to: Float, round: Float?) -> HoloModel.Look? {
            for t in stride(from: from, through: to, by: 0.2) + [to] {
                let eye: P3
                if let s = round, t >= s {
                    let v = DemoHead.way(t - s), a = v.angle * .pi / 180
                    eye = P3(sin(a), v.high / v.away, cos(a)).unit
                } else {
                    let v = HeadPlay.turn(t)
                    eye = HeadPose(yaw: v.yaw, pitch: v.pitch).inverse.turned(P3(0, 0, 1))
                }
                for k in 0..<HeadMap.count where born[k] == 0 && map.r[k] > 0 && ways[k].dot(eye) > 0.42 { (part.r[k], born[k]) = (map.r[k], max(0.001, t)) }
            }
            guard let g = grid else { return nil }
            let l = g.live(part, born)
            return HoloModel.Look(grid: g, forms: [l.form], born: l.born)
        }
    }
}
