import UIKit

/// Langes Tippen auf das App-Zeichen: Foto, Training oder abhaken, ohne Umweg. Die Einträge stehen in der Info.plist.
enum Quick: String {
    case photo, training, perfume, creatine

    @MainActor
    static func take(_ type: String) {
        switch Quick(rawValue: type) {
        case .photo: Way.shared.camera = true
        case .training: Way.shared.training = true
        case .perfume: AppStore.shared.tick(.perfume)
        case .creatine: AppStore.shared.tick(.creatine)
        case nil: break
        }
    }
}

/// Läuft die App schon, kommt das lange Tippen hier an. Beim Start steht es in den Optionen, siehe `Launch`.
final class QuickScene: NSObject, UIWindowSceneDelegate {
    func windowScene(_ windowScene: UIWindowScene, performActionFor shortcutItem: UIApplicationShortcutItem, completionHandler: @escaping (Bool) -> Void) {
        Quick.take(shortcutItem.type)
        completionHandler(true)
    }
}
