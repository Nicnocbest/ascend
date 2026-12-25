import Foundation

extension Demo {
    /// Nur für Screenshots: -habits 1 trägt ein, was an den letzten Abenden war
    @MainActor static func evenings(_ store: AppStore) {
        guard isOn, value("-habits") != nil else { return }
        let today = store.today
        store.update { d in
            for i in 1...9 {
                var l: [SkinHabit] = []
                if i == 3 || i == 6 { l.append(.salty) }
                if i % 4 == 1 { l.append(.sweet) }
                d.checks[(today - i).iso, default: DayChecks()].habits = l
            }
        }
    }
}
