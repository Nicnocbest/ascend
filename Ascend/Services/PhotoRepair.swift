import CoreGraphics
import Foundation

/// Von 1.3 bis 1.5 hat Ascend Fotos von vorne umgerechnet, damit wurde das Gesicht zu breit. Das nimmt es hier einmal zurück.
@MainActor
enum PhotoRepair {
    private static var busy = false
    /// So nah war das iPhone mit gestrecktem Arm meistens. Genau weiß man es nicht mehr, ein paar Zentimeter mehr oder weniger sieht man nicht.
    private nonisolated static let near = 48.0

    /// Fotos lassen sich nur lesen, solange das iPhone entsperrt ist. Was nicht klappt, kommt beim nächsten Öffnen dran.
    static func run(_ app: AppStore) async {
        guard !Demo.isOn, !busy, app.loaded else { return }
        busy = true
        defer { busy = false }
        for e in app.data.faces where e.guided && e.angle == .front && e.plain == nil {
            let url = PhotoVault.url(e.file)
            let new = await Task.detached(priority: .utility) { redo(url) }.value
            guard let new, let file = try? PhotoVault.save(new.0) else { continue }
            app.update { d in
                guard let i = d.faces.firstIndex(where: { $0.id == e.id }) else { return }
                d.faces[i].file = file
                d.faces[i].metrics = new.1
                d.faces[i].plain = true
            }
            // Erst wenn das neue sicher eingetragen ist, darf das alte weg
            if app.save() { PhotoVault.delete(e.file) }
        }
    }

    private nonisolated static func redo(_ url: URL) -> (CGImage, FaceMetrics)? {
        let W = FaceMeasure.width * FaceAnalyzer.scale, H = FaceMeasure.height * FaceAnalyzer.scale
        guard let d = try? Data(contentsOf: url), let i = Img.upright(d, maxSide: 4032), let px = Img.pixels(i, width: W, height: H) else { return nil }
        let full = Perspective.restore(px, from: near), half = Perspective.half(full)
        guard let out = Img.cg(full) else { return nil }
        return (out, FaceMetrics(eyes: FaceMeasure.eyes(half), skin: FaceMeasure.skin(half), light: FaceMeasure.light(half)))
    }
}
