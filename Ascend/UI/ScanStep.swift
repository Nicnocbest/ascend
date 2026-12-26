import SwiftUI

/// Ein Schritt mit der Kamera: erst die Hose, dann der Strichcode im Bad
struct ScanStep: View {
    enum Target: Equatable {
        case pants
        /// nil heißt: irgendein Strichcode
        case code(String?)
    }

    var target: Target
    /// Ascend ist vorn und die Kamera frei
    var live: Bool
    /// Du bist noch dabei, dann klingelt nichts
    var alive: () -> Void
    /// Geschafft. Beim Strichcode steht drin, welcher es war.
    var done: (String?) -> Void

    var body: some View { Color.clear }
}

/// Einstellungen zu „Raus aus dem Bett“: den Reiniger vorher einmal scannen
struct ScanSetup: View {
    var body: some View { EmptyView() }
}
