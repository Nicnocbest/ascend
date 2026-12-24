import Foundation

/// Lebensmittel, die jemand vielleicht nicht isst oder nicht verträgt
enum FoodKind: String, Codable, CaseIterable, Identifiable {
    case meat, fish, milk, egg, nuts, gluten, soy
    var id: String { rawValue }
}
