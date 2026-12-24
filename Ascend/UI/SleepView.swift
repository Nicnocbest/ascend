import SwiftUI

/// Wann du heute ins Bett solltest, letzte Zeile auf Home
struct SleepRow: View {
    @Environment(AppStore.self) private var store

    var body: some View {
        Button { Way.shared.open = .sleep } label: {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Schlaf").font(.body.weight(.semibold))
                    Text(store.data.health[store.today.iso]?.sleep.map { "\(Num.hours($0)) h letzte Nacht" } ?? "Noch keine Nacht").font(.subheadline).foregroundStyle(Ink.soft)
                }
                Spacer(minLength: 12)
                Image(systemName: "chevron.right").font(.system(size: 14, weight: .semibold)).foregroundStyle(Ink.faint)
            }
            .frame(minHeight: 72)
        }
        .buttonStyle(RowButton())
    }
}

/// Letzte Nacht, die Wochen davor und wann du heute schlafen gehst
struct SleepView: View {
    @Environment(AppStore.self) private var store

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Schlaf").font(.title2.weight(.semibold))
            Spacer()
        }
        .padding(24)
    }
}
