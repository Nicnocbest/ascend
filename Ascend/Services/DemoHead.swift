import Foundation

/// Nur für Bilder und Tests im Simulator: ein ausgedachter Kopf statt der Kamera.
/// -heads 2: so viele Scans gibt es schon. -scan 8.2: Der Scan bleibt nach so vielen Sekunden stehen. -turn 35: so steht der Kopf
@MainActor
final class DemoHead: HeadSource {
    nonisolated static var plays: Bool { Demo.isOn }

    /// Die Scans aus den Beispieldaten, einer pro Monat
    nonisolated static func scans(_ today: Day) -> [HeadScan]? {
        guard let n = Demo.value("-heads").flatMap(Int.init), n > 0 else { return nil }
        let ago = Demo.value("-ago").flatMap(Int.init) ?? 0
        return (0..<n).map { HeadScan(day: today - ago - 30 * (n - 1 - $0), file: "demo-kopf-\($0)") }
    }

    /// Von Scan zu Scan werden die Haare länger
    nonisolated static func map(_ file: String) -> HeadMap? {
        guard Demo.isOn, file.hasPrefix("demo-kopf-"), let k = Float(file.dropFirst(10)) else { return nil }
        return seen(HeadPlay.person(HeadVault.neutral, later: k * 0.9))
    }

    /// Der Hinterkopf und alles ganz oben gilt als ergänzt, wie bei einem echten Scan
    nonisolated private static func seen(_ m: HeadMap) -> HeadMap {
        var m = m
        for i in 0..<HeadMap.rows {
            let y = HeadMap.height(Float(i))
            for j in 0..<HeadMap.cols where abs(HeadMap.degrees(j)) > 100 || y > 120 || y < -112 { m.seen[i * HeadMap.cols + j] = 0 }
        }
        return m
    }

    // MARK: Scannen

    var news: ((HeadNews) -> Void)?
    private var clock: Task<Void, Never>?
    private let map = seen(HeadPlay.person(HeadVault.neutral))
    private var part = HeadMap(), born = [Float](repeating: 0, count: HeadMap.count)
    private lazy var grid = HoloGrid(map, every: 2, gap: 3)
    private lazy var ways: [P3] = (0..<HeadMap.count).map { map.seen[$0] > 0 ? map.normal($0 / HeadMap.cols, $0 % HeadMap.cols) ?? P3(0, 0, -1) : P3(0, 0, -1) }

    func start() {
        let stop = Demo.value("-scan").flatMap(Float.init)
        clock = Task {
            var t: Float = 0, drawn: Float = -1, last = Date()
            // Zum Stehenbleiben spult er vor
            if let stop { while t < stop { t += 0.1; see(t); news?(HeadNews(time: t, view: view(t))) } }
            while !Task.isCancelled {
                if t - drawn > 0.24 || stop != nil && drawn < 0 {
                    drawn = t
                    see(t)
                    let l = grid.live(part, born)
                    news?(HeadNews(time: t, look: HoloModel.Look(grid: grid, forms: [l.form], born: l.born)))
                }
                news?(HeadNews(time: t, view: view(t)))
                try? await Task.sleep(for: .milliseconds(40))
                // Im Simulator dauert manches länger, die Zeit läuft trotzdem
                if stop == nil { t += Float(min(0.2, Date().timeIntervalSince(last))) }
                last = Date()
            }
        }
    }

    func stop() {
        clock?.cancel()
        news = nil
    }

    func finish(_ neutral: HeadMap, onto before: HeadMap?, mirrored: Bool) async -> HeadMap { map }

    private func view(_ t: Float) -> (yaw: Float, pitch: Float, roll: Float) {
        let v = HeadPlay.turn(t)
        return (v.yaw, -v.pitch, 0)
    }

    /// Was in dieser Lage zur Kamera zeigt, ist gescannt
    private func see(_ t: Float) {
        let v = HeadPlay.turn(t), eye = HeadPose(yaw: v.yaw, pitch: v.pitch).inverse.turned(P3(0, 0, 1))
        for k in 0..<HeadMap.count where born[k] == 0 && ways[k].dot(eye) > 0.42 { (part.r[k], born[k]) = (map.r[k], max(0.001, t)) }
    }
}
