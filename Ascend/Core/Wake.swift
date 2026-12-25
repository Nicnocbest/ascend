import Foundation

/// Der Wecker. Er klingelt über AlarmKit, also auch bei Stumm und „Nicht stören“. Die Uhrzeiten selbst stehen in `Settings.wakeWork` und `wakeFree`.
struct Wake: Codable, Equatable {
    /// Ein einzelner Morgen, der anders ist
    struct Once: Codable, Equatable {
        var day: Day
        /// Stunden, nil heißt: an diesem Morgen gar nicht
        var hour: Double?
    }

    /// An Schultagen
    var work = true
    /// Am Wochenende und in den Ferien
    var free = false
    var once: Once? = nil
}
