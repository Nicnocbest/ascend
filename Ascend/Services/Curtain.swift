import SwiftUI
import UIKit

/// Vorhang in einem eigenen Fenster. Er liegt auch über offenen Blättern, und die bleiben darunter, wie sie waren.
@MainActor
final class Curtain {
    private var window: UIWindow?

    /// Hängt er gerade? Hat iOS die App im Hintergrund abgeräumt, zählt das alte Fenster nicht mehr.
    var up: Bool { window?.windowScene.map { UIApplication.shared.connectedScenes.contains($0) } ?? false }

    /// Nur nötig, wenn etwas über der App liegt. Sonst deckt die Startansicht selbst ab, mit dem Berg.
    func show(for lock: LockService) {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.filter { $0.activationState != .foregroundActive }
        guard !up, let scene = scenes.first(where: { s in s.windows.contains { w in w.rootViewController.map { Self.covered($0) } ?? false } }) else { return }
        let host = UIHostingController(rootView: CurtainView(lock: lock))
        host.view.backgroundColor = .black
        let w = UIWindow(windowScene: scene)
        w.windowLevel = UIWindow.Level(rawValue: UIWindow.Level.alert.rawValue + 1)
        w.backgroundColor = .black
        w.overrideUserInterfaceStyle = .dark
        w.accessibilityViewIsModal = true
        w.rootViewController = host
        w.isHidden = false
        w.layoutIfNeeded()
        window = w
    }

    /// Liegt ein Blatt, ein Dialog oder ein ganzer Bildschirm darüber?
    private static func covered(_ v: UIViewController) -> Bool { v.presentedViewController != nil || v.children.contains { covered($0) } }

    func hide() {
        window?.isHidden = true
        window = nil
    }
}

/// Sieht aus wie der Sperrbildschirm der App, nur ohne Berg
private struct CurtainView: View {
    var lock: LockService

    /// Nur Vorhang für die App-Übersicht, nichts zum Entsperren
    private var asleep: Bool { !lock.shut || lock.asking }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            VStack(alignment: .leading, spacing: 30) {
                Spacer()
                Text("Ascend").font(.tall(96)).padding(.leading, -3).accessibilityAddTraits(.isHeader)
                Button { Task { await lock.unlock(enabled: true, tapped: true) } } label: { Label("Entsperren", systemImage: "faceid") }
                    .buttonStyle(SolidButton())
                    .opacity(asleep ? 0 : 1)
                    .animation(.easeOut(duration: 0.25).delay(asleep ? 0 : 0.4), value: asleep)
                    .disabled(asleep)
                    .accessibilityHidden(asleep)
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 20)
        }
        .foregroundStyle(.white)
    }
}
