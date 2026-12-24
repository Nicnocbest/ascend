import SwiftUI

/// „Werde ich krank?“ auf Home. Immer da, auch wenn alles in Ordnung ist.
struct WarnRow: View {
    @Environment(AppStore.self) private var store

    var body: some View {
        let r = HealthBaseline.reading(store.data, today: store.today)
        Button { Way.shared.open = .warn } label: {
            HStack {
                Text("Werde ich krank?").font(.subheadline.weight(.semibold))
                Spacer(minLength: 12)
                Text(r.title).font(.subheadline).foregroundStyle(Ink.soft)
                Image(systemName: "chevron.right").font(.system(size: 14, weight: .semibold)).foregroundStyle(Ink.faint)
            }
            .frame(minHeight: 48)
        }
        .buttonStyle(RowButton())
    }
}

/// Die ganze Frühwarnung auf einer Seite
struct WarnView: View {
    @Environment(AppStore.self) private var store

    var body: some View {
        let r = HealthBaseline.reading(store.data, today: store.today)
        VStack(alignment: .leading, spacing: 8) {
            Text(r.title).font(.title2.weight(.semibold))
            Text(r.detail).foregroundStyle(Ink.soft)
            Spacer()
        }
        .padding(24)
    }
}
