import SwiftUI
import UIKit

/// Zeigt neue Berge und Abzeichen genau einmal, wenn auf Home gerade sonst nichts los ist
struct Cheer: View {
    /// Home ist zu sehen, nichts liegt darüber und kein Funke fliegt
    var free: Bool
    @Environment(AppStore.self) private var store
    @State private var feast: Feast?
    /// Danach soll die Level-Seite aufgehen
    @State private var more = false

    private struct Key: Equatable {
        var free: Bool
        var ids: [String]?
        /// Noch nie nachgesehen
        var early: Bool
    }

    var body: some View {
        let due = Feast(store.data, Level(store.data, today: store.today))
        Color.clear
            .sheet(item: $feast, onDismiss: next) { f in FeastView(feast: f) { more = true } }
            .task(id: Key(free: free, ids: due?.ids, early: store.data.feats == nil)) { await look(due) }
    }

    private func look(_ due: Feast?) async {
        guard free, !Demo.isOn || Demo.value("-feast") != nil else { return }
        guard let due else {
            // Ab jetzt ist alles, was kommt, wirklich neu
            if store.data.feats == nil { store.update { Feast.seen(nil, in: &$0) } }
            return
        }
        // Erst die Startseite ankommen lassen. Die Neuigkeiten nach einem Update gehen vor.
        try? await Task.sleep(for: .milliseconds(1600))
        while !Task.isCancelled {
            if Self.clear {
                store.update { Feast.seen(due, in: &$0) }
                feast = due
                return
            }
            try? await Task.sleep(for: .seconds(1))
        }
    }

    private func next() {
        guard more else { return }
        more = false
        Way.shared.open = .level
    }

    /// Liegt irgendwo etwas darüber? Das Blatt mit den Neuigkeiten, die Kamera und die Pflege gehören nicht alle zu Home, deshalb beim Fenster selbst nachsehen.
    private static var clear: Bool {
        func covered(_ v: UIViewController) -> Bool { v.presentedViewController != nil || v.children.contains { covered($0) } }
        let windows = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap(\.windows)
        return !windows.contains { w in w.rootViewController.map { covered($0) } ?? false }
    }
}

/// Ein neuer Berg im ersten Licht oder eine große Münze, darunter der Rest
struct FeastView: View {
    var feast: Feast
    /// Die Level-Seite öffnen, sobald dieses Blatt zu ist
    var more: () -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var calm
    @Environment(\.dynamicTypeSize) private var type
    @State private var share = 0.4
    @State private var flare = 0.0
    @State private var arrived = 0

    private static let high = 372.0, over = 60.0

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if let s = feast.summit { mountain(s.leg) } else if let m = feast.medal { coin(m) }
                VStack(alignment: .leading, spacing: 0) {
                    words
                    if !feast.rest.isEmpty { rest.padding(.top, 26) }
                }
                .padding(.horizontal, 24)
            }
            .padding(.bottom, 20)
        }
        .scrollIndicators(.hidden)
        .scrollBounceBehavior(.basedOnSize)
        .safeAreaInset(edge: .bottom, spacing: 0) { foot }
        .background(.black)
        .presentationDragIndicator(.visible)
        .sensoryFeedback(.success, trigger: arrived)
        .task { await climb() }
        // Home setzt den Wunsch nach der Kamera sofort zurück, deshalb zählt hier der gemeldete Wert
        .onChange(of: wanted) { _, now in if now { dismiss() } }
    }

    /// Etwas anderes soll aufgehen, zum Beispiel aus einer Mitteilung. Zwei Blätter auf einmal gehen nicht.
    private var wanted: Bool { Way.shared.open != nil || Way.shared.camera || Way.shared.training || CareRouter.shared.open != nil }

    /// Der Punkt läuft das letzte Stück hoch, dann flammt das Licht kurz auf
    private func climb() async {
        guard !calm else {
            share = 1
            return
        }
        withAnimation(.easeInOut(duration: 1.5).delay(0.3)) { share = 1 }
        try? await Task.sleep(for: .milliseconds(1700))
        guard !Task.isCancelled else { return }
        arrived += 1
        withAnimation(.easeOut(duration: 0.18)) { flare = 1 }
        try? await Task.sleep(for: .milliseconds(200))
        withAnimation(.easeOut(duration: 1.6)) { flare = 0 }
    }

    // MARK: Oben

    private func mountain(_ leg: Leg) -> some View {
        GeometryReader { g in
            PanoramaView(scene: Panorama(level: leg.number, width: g.size.width, height: Self.high + Self.over, top: Self.over + 118, alone: true), share: share, flare: flare)
                .frame(width: g.size.width, height: Self.high + Self.over)
                .offset(y: -Self.over)
        }
        .frame(height: Self.high)
    }

    private func coin(_ m: Medal) -> some View {
        GlowCoin(medal: m, light: 0.25 + 0.75 * share + 0.3 * flare).scaleEffect(0.86 + 0.14 * share + 0.03 * flare).frame(maxWidth: .infinity).frame(height: Self.high - 20)
    }

    // MARK: Worte

    private var words: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(feast.when).font(.subheadline).foregroundStyle(Ink.soft)
            if let s = feast.summit {
                Text(s.leg.name).font(.largeTitle.weight(.bold)).padding(.top, 2).accessibilityAddTraits(.isHeader)
                Text(Climb.text(s.leg.peak.height)).font(.tall(64)).lineLimit(1).padding(.leading, -2).frame(height: 62).padding(.top, 4)
                if !feast.below.isEmpty { Text(feast.below).padding(.top, 8) }
            } else if let m = feast.medal {
                Text(m.title).font(.largeTitle.weight(.bold)).lineLimit(type.isAccessibilitySize ? nil : 2).minimumScaleFactor(0.7).padding(.top, 2).accessibilityAddTraits(.isHeader)
                Text(m.text).padding(.top, 6)
            }
            Text(feast.ahead).foregroundStyle(Ink.soft).padding(.top, 8)
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Bis zu drei stehen mit Namen da, mehr nur noch als Münzen
    @ViewBuilder private var rest: some View {
        let list = feast.rest
        if list.count < 4 {
            VStack(spacing: 0) {
                ForEach(list) { m in
                    Hairline()
                    HStack(spacing: 14) {
                        Coin(medal: m).accessibilityHidden(true)
                        Text(m.title).font(.body.weight(.semibold))
                        Spacer(minLength: 8)
                        if let d = m.day { Text(d.dayMonth).font(.subheadline).foregroundStyle(Ink.soft) }
                    }
                    .frame(minHeight: 60)
                    .accessibilityElement(children: .combine)
                }
                Hairline()
            }
        } else {
            VStack(alignment: .leading, spacing: 14) {
                Hairline()
                Text(feast.medal == nil ? "Dazu \(list.count) Abzeichen" : "Und \(list.count) weitere Abzeichen").font(.body.weight(.semibold))
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 40), spacing: 8)], alignment: .leading, spacing: 10) {
                    ForEach(list) { Coin(medal: $0, size: 40).accessibilityElement(children: .ignore).accessibilityLabel($0.title) }
                }
            }
        }
    }

    private var foot: some View {
        VStack(spacing: 2) {
            Button("Weiter") { dismiss() }.buttonStyle(SolidButton())
            Button("Level ansehen") { more(); dismiss() }.font(.subheadline).foregroundStyle(Ink.soft).frame(maxWidth: .infinity, minHeight: 44).buttonStyle(RowButton())
        }
        .padding(.horizontal, 24)
        .padding(.top, 14)
        .padding(.bottom, 6)
        .background(.black)
        .overlay(alignment: .top) {
            LinearGradient(colors: [.black.opacity(0), .black], startPoint: .top, endPoint: .bottom).frame(height: 28).offset(y: -28).allowsHitTesting(false)
        }
    }
}
