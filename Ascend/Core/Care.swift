import Foundation

/// Womit du dein Gesicht pflegst, in der Reihenfolge, in der es drankommt
enum CareItem: String, Codable, CaseIterable, Identifiable {
    case wash, serum, cream, sun
    var id: String { rawValue }
}

/// Wann die Pflege dran ist
enum CareMoment: String, Codable, CaseIterable, Identifiable {
    case morning, workout, evening
    var id: String { rawValue }
}

/// Deine Pflege: was du hast und woran erinnert wird
struct Care: Codable, Equatable {
    /// Seit diesem Tag gehört die Pflege zu deinen Haken
    var from: Day
    var items: [CareItem] = [.wash, .cream]
    /// Ab diesem Tag fragt die App, ob das bestellte Augenserum da ist
    var serumDue: Day? = Day(2026, 12, 28)
    /// Seit diesem Tag nimmst du das Augenserum
    var serumFrom: Day? = nil
    /// Nach dem Training ans Waschen erinnern
    var afterWorkout = true
    /// Auch abends erinnern
    var evening = false
    /// Wann das letzte sicher erkannte Krafttraining zu Ende war, in Ascend oder von der Fitbit
    var sweat: Date? = nil
}
