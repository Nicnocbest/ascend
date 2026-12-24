import Foundation

/// Was gestern war und auf die Haut gehen kann. Nur antippen, nichts wird gezählt.
enum SkinHabit: String, Codable, CaseIterable, Identifiable {
    /// Viel Süßes oder süße Getränke
    case sweet
    /// Abends spät und salzig gegessen
    case salty
    /// Etwas Neues ins Gesicht gemacht
    case new
    /// An Pickeln gedrückt
    case picked
    var id: String { rawValue }
}

struct SkinTip: Identifiable, Equatable {
    var id: String
    var title: String
    var text: String
    /// Studie dazu, Kennung aus `Science`
    var finding: String? = nil
}

/// Macht aus dem Foto von ganz nah, deinem Schlaf und dem, was gestern war, Tipps für heute
enum SkinTips {
    /// Was heute dran ist, das Wichtigste zuerst, höchstens vier
    static func today(_ d: AppData, _ today: Day) -> [SkinTip] { [] }

    /// Ein kurzer Satz für die Mitteilung am Morgen
    static func morning(_ d: AppData, _ today: Day) -> String? { nil }

    /// Was bei dir auffällt, sobald genug Tage da sind
    static func pattern(_ d: AppData, _ today: Day) -> String? { nil }
}
