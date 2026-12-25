import Foundation
import Observation

/// Was beim Messen passiert ist. Hakt es im Hintergrund, steht hier, woran es lag. Bleibt auf dem iPhone, höchstens 150 Zeilen.
@MainActor
@Observable
final class PostureLog {
    static let shared = PostureLog()
    private static let key = "postureLog", most = 150

    private(set) var lines: [String]

    private init() { lines = UserDefaults.standard.stringArray(forKey: Self.key) ?? [] }

    func add(_ text: String) {
        let c = Calendar.current.dateComponents([.day, .month, .hour, .minute, .second], from: Date())
        func two(_ n: Int?) -> String { let v = n ?? 0; return v < 10 ? "0\(v)" : "\(v)" }
        lines.append("\(two(c.day)).\(two(c.month)). \(two(c.hour)):\(two(c.minute)):\(two(c.second))  \(text)")
        if lines.count > Self.most { lines.removeFirst(lines.count - Self.most) }
        UserDefaults.standard.set(lines, forKey: Self.key)
    }

    /// Zum Verschicken
    var text: String { lines.joined(separator: "\n") }
}
