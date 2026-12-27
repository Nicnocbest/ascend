import PhotosUI
import SwiftUI
import UIKit

/// Bild von einem Produkt: dein eigenes Foto, sonst eins, das schon in der App liegt, sonst eine Zeichnung
struct ProductView: View {
    var product: Product
    @State private var pictures = Pictures.shared

    /// Dunkles Glas zwischen den Linien
    private static let line = 3.4

    var body: some View {
        Group {
            if let i = pictures.product(product) {
                if i.cutOut {
                    // Ein weicher Schein dahinter, sonst verschwinden dunkle Flaschen im Schwarz
                    Image(uiImage: i).resizable().scaledToFit().shadow(color: .white.opacity(0.28), radius: 12)
                } else {
                    Image(uiImage: i).resizable().scaledToFit().clipShape(.rect(cornerRadius: 12))
                }
            } else {
                Canvas { c, size in draw(c, size) }.aspectRatio(CGFloat(ProductDrawing.width / ProductDrawing.height), contentMode: .fit)
            }
        }
        .accessibilityHidden(true)
    }

    private func draw(_ c: GraphicsContext, _ size: CGSize) {
        let k = Double(size.width) / ProductDrawing.width
        for l in ProductDrawing.lines(product) {
            let path = Path { p in
                p.addLines(l.p.map { CGPoint(x: $0.x * k, y: $0.y * k) })
                if l.closed { p.closeSubpath() }
            }
            if l.fill > 0 { c.fill(path, with: .color(.white.opacity(l.fill))) }
            c.stroke(path, with: .color(.white.opacity(l.tone)), style: StrokeStyle(lineWidth: CGFloat(Self.line * k), lineCap: .round, lineJoin: .round))
        }
    }
}

/// Dasselbe Bild zum Antippen: Foto machen, eins auswählen oder wieder zurück. Bei Wasser und Luft gibt es nichts zu ändern.
struct ProductButton: View {
    var product: Product

    var body: some View {
        if product.bought {
            PictureMenu(key: product.rawValue, lift: true, name: product.label) { ProductView(product: product) }
        } else {
            ProductView(product: product)
        }
    }
}

/// Menü zum Ändern eines Bildes, das nur auf diesem iPhone liegt
struct PictureMenu<Label: View>: View {
    var key: String
    /// Das Ding im Bild freistellen
    var lift: Bool
    /// Wird vorgelesen
    var name: String
    @ViewBuilder var label: Label

    @State private var pictures = Pictures.shared
    @State private var picking = false
    @State private var shooting = false
    @State private var item: PhotosPickerItem?
    @State private var working = false
    @State private var failed = false

    var body: some View {
        Menu {
            if UIImagePickerController.isSourceTypeAvailable(.camera) { Button("Foto machen", systemImage: "camera") { shooting = true } }
            Button("Aus Fotos wählen", systemImage: "photo") { picking = true }
            if pictures.own(key) != nil { Button("Eigenes Bild entfernen", systemImage: "trash", role: .destructive) { withAnimation(.snappy) { pictures.remove(key) } } }
        } label: {
            label.opacity(working ? 0.4 : 1).overlay { if working { ProgressView().tint(.white) } }.contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Bild ändern, \(name)")
        .photosPicker(isPresented: $picking, selection: $item, matching: .images)
        .onChange(of: item) { _, i in
            guard let i else { return }
            item = nil
            take { try? await i.loadTransferable(type: Data.self) }
        }
        .fullScreenCover(isPresented: $shooting) { CameraSheet { d in take { d } }.ignoresSafeArea() }
        .alert("Das Bild ließ sich nicht laden", isPresented: $failed) { Button("OK") {} } message: { Text("Liegt es noch in iCloud, öffne es kurz in der Fotos-App und probier es nochmal.") }
    }

    private func take(_ load: @escaping () async -> Data?) {
        working = true
        Task {
            let d = await load(), ok: Bool
            if let d { ok = await pictures.save(d, as: key, lift: lift) } else { ok = false }
            withAnimation(.snappy) { working = false }
            failed = !ok
        }
    }
}

/// Die Kamera von iOS. Für ein Foto vom Produkt reicht sie.
private struct CameraSheet: UIViewControllerRepresentable {
    var done: (Data) -> Void
    @Environment(\.dismiss) private var dismiss

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let c = UIImagePickerController()
        c.sourceType = .camera
        c.cameraCaptureMode = .photo
        c.delegate = context.coordinator
        return c
    }

    func updateUIViewController(_ c: UIImagePickerController, context: Context) {}

    func makeCoordinator() -> Finish { Finish(self) }

    final class Finish: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        private let sheet: CameraSheet
        init(_ s: CameraSheet) { sheet = s }

        func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            if let d = (info[.originalImage] as? UIImage)?.jpegData(compressionQuality: 0.95) { sheet.done(d) }
            sheet.dismiss()
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) { sheet.dismiss() }
    }
}
