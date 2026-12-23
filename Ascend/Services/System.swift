import AVFoundation
import Foundation
import LocalAuthentication
import Observation
import SwiftUI
import UniformTypeIdentifiers
import UserNotifications

/// Face ID vor deinen Fotos und Werten
@MainActor
@Observable
final class LockService {
    private(set) var open = false
    @ObservationIgnored private var left: Date?
    @ObservationIgnored private var asking = false
    @ObservationIgnored private var asked = Date.distantPast

    /// tapped: du hast selbst auf Entsperren getippt
    func unlock(enabled: Bool, tapped: Bool = false) async {
        guard enabled, !Demo.isOn else { open = true; return }
        guard !open, !asking, tapped || Date().timeIntervalSince(asked) > 2 else { return }
        asking = true
        defer { asking = false; asked = Date() }
        let c = LAContext()
        var e: NSError?
        guard c.canEvaluatePolicy(.deviceOwnerAuthentication, error: &e) else { open = true; return }
        open = (try? await c.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: "Damit nur du deine Fotos siehst")) ?? false
    }

    func leave() { if open { left = Date() } }

    /// Erst nach einer Minute wieder sperren, sonst nervt es zwischen zwei Sätzen
    func back() {
        if let l = left, Date().timeIntervalSince(l) > 60 { open = false }
        left = nil
    }
}

enum Notifier {
    static func allow() async -> Bool {
        (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])) ?? false
    }

    private static func add(_ id: String, _ title: String, _ body: String, _ trigger: UNNotificationTrigger) {
        let c = UNMutableNotificationContent()
        c.title = title
        c.body = body
        c.sound = .default
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: id, content: c, trigger: trigger))
    }

    static func schedule(_ s: Settings) {
        let n = UNUserNotificationCenter.current()
        n.removePendingNotificationRequests(withIdentifiers: ["morning", "sunday"])
        if s.morningReminder {
            add("morning", "Foto und Kreatin", "Dauert eine Minute.", UNCalendarNotificationTrigger(dateMatching: DateComponents(hour: s.reminderHour, minute: s.reminderMinute), repeats: true))
        }
        if s.sundayReminder {
            add("sunday", "Dein Wochenreport", "Heute auch beide Seiten fotografieren.", UNCalendarNotificationTrigger(dateMatching: DateComponents(hour: 11, minute: 0, weekday: 1), repeats: true))
        }
    }

    static func rest(after seconds: Int, _ next: String) {
        cancelRest()
        guard seconds > 1 else { return }
        add("rest", "Pause vorbei", next, UNTimeIntervalNotificationTrigger(timeInterval: Double(seconds), repeats: false))
    }

    static func cancelRest() {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: ["rest"])
    }
}

/// Eine einzige Datei mit allem: Werte, Trainings und Fotos
struct BackupFile: FileDocument {
    static let type = UTType(exportedAs: "de.nicnocc.ascend.backup", conformingTo: .data)
    static var readableContentTypes: [UTType] { [type, .data] }

    private struct Content: Codable {
        var data: AppData
        var photos: [String: Data]
    }

    var raw: Data

    @MainActor
    init(_ store: AppStore) throws {
        var photos: [String: Data] = [:]
        for f in store.data.faces { if let d = try? Data(contentsOf: PhotoVault.url(f.file)) { photos[f.file] = d } }
        let e = PropertyListEncoder()
        e.outputFormat = .binary
        raw = try e.encode(Content(data: store.data, photos: photos))
    }

    init(configuration: ReadConfiguration) throws { raw = configuration.file.regularFileContents ?? Data() }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper { FileWrapper(regularFileWithContents: raw) }

    @MainActor
    static func restore(_ url: URL, into store: AppStore) throws {
        let ok = url.startAccessingSecurityScopedResource()
        defer { if ok { url.stopAccessingSecurityScopedResource() } }
        let c = try PropertyListDecoder().decode(Content.self, from: Data(contentsOf: url))
        for (name, d) in c.photos where !name.contains("/") && !name.contains("..") {
            try d.write(to: PhotoVault.url(name), options: [.atomic, .completeFileProtection])
        }
        store.replace(with: c.data)
    }
}

/// Zeitraffer aus allen Gesichtsfotos als Video
enum Timelapse {
    static let size = CGSize(width: 1024, height: 1360)

    static func export(_ files: [String], perPhoto: Double = 0.16) async throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("Ascend-Zeitraffer.mp4")
        try? FileManager.default.removeItem(at: url)
        let writer = try AVAssetWriter(outputURL: url, fileType: .mp4)
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: Int(size.width), AVVideoHeightKey: Int(size.height),
        ])
        input.expectsMediaDataInRealTime = false
        let pool = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey as String: Int(size.width), kCVPixelBufferHeightKey as String: Int(size.height),
        ])
        writer.add(input)
        guard writer.startWriting() else { throw writer.error ?? CocoaError(.fileWriteUnknown) }
        writer.startSession(atSourceTime: .zero)
        let steps = files + [files.last].compactMap { $0 }
        for (i, f) in steps.enumerated() {
            guard let cg = PhotoVault.image(f)?.cgImage else { continue }
            while !input.isReadyForMoreMediaData { try await Task.sleep(for: .milliseconds(5)) }
            guard let p = pool.pixelBufferPool else { break }
            var b: CVPixelBuffer?
            CVPixelBufferPoolCreatePixelBuffer(nil, p, &b)
            guard let b else { continue }
            CVPixelBufferLockBaseAddress(b, [])
            if let c = CGContext(data: CVPixelBufferGetBaseAddress(b), width: Int(size.width), height: Int(size.height), bitsPerComponent: 8,
                                 bytesPerRow: CVPixelBufferGetBytesPerRow(b), space: Img.rgb,
                                 bitmapInfo: CGImageAlphaInfo.noneSkipFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue) {
                c.draw(cg, in: CGRect(origin: .zero, size: size))
            }
            CVPixelBufferUnlockBaseAddress(b, [])
            pool.append(b, withPresentationTime: CMTime(seconds: Double(i) * perPhoto, preferredTimescale: 600))
        }
        input.markAsFinished()
        writer.endSession(atSourceTime: CMTime(seconds: Double(steps.count) * perPhoto + 0.6, preferredTimescale: 600))
        await writer.finishWriting()
        if writer.status != .completed { throw writer.error ?? CocoaError(.fileWriteUnknown) }
        return url
    }
}
