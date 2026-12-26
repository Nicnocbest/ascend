import SwiftUI

/// Rechnen, bis der Wecker Ruhe gibt
struct MathStep: View {
    var goal: Int
    /// Du bist noch dabei, dann klingelt nichts
    var alive: () -> Void
    /// So viele sind schon richtig
    var count: (Int) -> Void

    var body: some View { Color.clear }
}
