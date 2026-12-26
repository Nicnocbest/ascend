import Foundation

/// Ein Scan vom Kopf. Die Form selbst liegt als eigene Datei daneben.
struct HeadScan: Codable, Identifiable, Equatable {
    var id = UUID()
    var day: Day
    var file: String
}
