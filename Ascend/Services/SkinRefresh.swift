import CoreGraphics
import Foundation

/// Misst ältere Fotos von ganz nah einmal neu, wenn die Erkennung besser geworden ist. Sonst sähe es aus, als wären über Nacht Mitesser dazugekommen.
@MainActor
enum SkinRefresh {
    private static var busy = false

    /// Fotos lassen sich nur lesen, solange das iPhone entsperrt ist. Was nicht klappt, kommt beim nächsten Öffnen dran.
    static func run(_ app: AppStore) async {
        guard !Demo.isOn, !busy, app.loaded else { return }
        busy = true
        defer { busy = false }
        for e in app.data.skin ?? [] where e.scan.version != SkinScan.current {
            let url = PhotoVault.url(e.file)
            let image = await Task.detached(priority: .utility) { (try? Data(contentsOf: url)).flatMap { Img.upright($0, maxSide: 4032) } }.value
            guard let image, let new = try? await SkinAnalyzer.process(image).scan else { continue }
            app.update { d in
                guard let i = d.skin?.firstIndex(where: { $0.id == e.id }) else { return }
                d.skin?[i].scan = new
            }
        }
    }
}
