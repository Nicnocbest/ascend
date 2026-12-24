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
    /// Face ID fragt gerade
    private(set) var asking = false
    /// Wieder gesperrt, während ein Blatt oder das Training offen ist. Der Vorhang bleibt dann, bis Face ID geklappt hat.
    private(set) var shut = false
    @ObservationIgnored private var left: Date?
    @ObservationIgnored private var asked = Date.distantPast
    @ObservationIgnored private let curtain = Curtain()
    @ObservationIgnored private var watching = false

    /// tapped: du hast selbst auf Entsperren getippt
    func unlock(enabled: Bool, tapped: Bool = false) async {
        watch()
        guard enabled, !Demo.isOn else { release(); return }
        guard !open || shut, !asking, tapped || Date().timeIntervalSince(asked) > 2 else { return }
        asking = true
        defer { asking = false; asked = Date() }
        let c = LAContext()
        var e: NSError?
        guard c.canEvaluatePolicy(.deviceOwnerAuthentication, error: &e) else { release(); return }
        if (try? await c.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: "Damit nur du deine Fotos siehst")) ?? false { release() }
    }

    private func release() {
        open = true
        shut = false
        curtain.hide()
    }

    /// iOS macht das Bild für die App-Übersicht, sobald die App im Hintergrund ist. Bis dahin muss der Vorhang hängen.
    private func watch() {
        guard !watching, !Demo.isOn else { return }
        watching = true
        let c = NotificationCenter.default
        c.addObserver(forName: UIScene.didEnterBackgroundNotification, object: nil, queue: nil) { [weak self] _ in MainActor.assumeIsolated { if let self { self.leave() } } }
        c.addObserver(forName: UIScene.didActivateNotification, object: nil, queue: nil) { [weak self] _ in MainActor.assumeIsolated { if let self { self.back() } } }
    }

    func leave() {
        guard !Demo.isOn else { return }
        if open, !shut { left = Date() }
        curtain.show(for: self)
    }

    /// Erst nach einer Minute wieder sperren, sonst nervt es zwischen zwei Sätzen
    func back() {
        let long = left.map { Date().timeIntervalSince($0) > 60 } ?? false
        left = nil
        if curtain.up {
            // Offene Blätter und das Training bleiben unter dem Vorhang stehen
            if long { shut = true }
            if !shut { curtain.hide() }
        } else if long {
            open = false
        }
    }
}

/// Diese Installation: Version und bis wann sie läuft
enum Install {
    static let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""

    /// Steht im Profil, mit dem die App signiert wurde. Im Simulator gibt es keins.
    static let ends: Date? = {
        // Nur für Screenshots: so viele Tage bis zum Ablauf
        if let n = Demo.value("-ends").flatMap(Double.init) { return Date().addingTimeInterval(n * 86_400) }
        guard let u = Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision"), let d = try? Data(contentsOf: u) else { return nil }
        return Expiry.date(in: d)
    }()
}

/// Seite, die gleich aufgehen soll, von Home aus oder nach dem Antippen einer Mitteilung
@MainActor
@Observable
final class Way {
    static let shared = Way()

    enum Spot: String, Identifiable {
        case warn, sleep
        var id: String { rawValue }
    }

    var open: Spot?
}

enum Notifier {
    /// Ganz am Anfang aufrufen, sonst geht das Antippen verloren, wenn die App dafür erst starten muss
    static func listen() { UNUserNotificationCenter.current().delegate = gate }

    private static let gate = Gate()

    /// Zeigt Mitteilungen auch in der offenen App und öffnet beim Antippen die passende Anleitung
    private final class Gate: NSObject, UNUserNotificationCenterDelegate {
        func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification, withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
            let id = notification.request.identifier
            // Das Ende der Pause siehst und hörst du im Training schon. Und wer die Anleitung offen hat, braucht keine Erinnerung daran.
            let guided = Thread.isMainThread && MainActor.assumeIsolated { CareRouter.shared.open != nil }
            let quiet = id == "rest" || (guided && CareRouter.moment(id) != nil)
            completionHandler(quiet ? [] : [.banner, .list, .sound])
        }

        func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse, withCompletionHandler completionHandler: @escaping () -> Void) {
            let id = response.notification.request.identifier
            Task { @MainActor in BedtimeNotice.tapped(id) }
            if response.actionIdentifier == UNNotificationDefaultActionIdentifier {
                Task { @MainActor in CareRouter.shared.tapped(id, AppStore.shared.data) }
            }
            completionHandler()
        }
    }

    static func allow() async -> Bool {
        let ok = (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])) ?? false
        if ok { planExpiry() }
        return ok
    }

    /// Bei jedem Start: Texte und Zeiten neu eintragen, falls Mitteilungen erlaubt sind
    static func refresh(_ d: AppData) async {
        guard !Demo.isOn else { return }
        let n = await UNUserNotificationCenter.current().notificationSettings()
        guard n.authorizationStatus == .authorized || n.authorizationStatus == .provisional else { return }
        schedule(d)
        planExpiry()
    }

    /// Einen Tag vor dem Ablauf Bescheid geben. Gleiche Kennung, deshalb gibt es sie nie doppelt.
    private static func planExpiry() {
        let n = UNUserNotificationCenter.current()
        n.removePendingNotificationRequests(withIdentifiers: ["expiry"])
        n.removeDeliveredNotifications(withIdentifiers: ["expiry"])
        guard let end = Install.ends, let at = Expiry.reminder(for: end, now: Date()) else { return }
        let when = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: at)
        add("expiry", "Ascend läuft morgen ab", "Steck das iPhone an den PC und öffne „Ascend installieren“. Deine Daten bleiben da.",
            UNCalendarNotificationTrigger(dateMatching: when, repeats: false))
    }

    private static func add(_ id: String, _ title: String, _ body: String, _ trigger: UNNotificationTrigger) {
        let c = UNMutableNotificationContent()
        c.title = title
        c.body = body
        c.sound = .default
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: id, content: c, trigger: trigger))
    }

    /// Nach einer Änderung in den Einstellungen. Was zur Pflege gehört, kommt aus dem Speicher dazu.
    @MainActor
    static func schedule(_ s: Settings) {
        var d = AppStore.shared.data
        d.settings = s
        schedule(d)
    }

    /// Trägt alles neu ein, was regelmäßig kommt. Morgens gibt es nur eine Mitteilung, für Foto, Pflege und Tagesform zusammen.
    static func schedule(_ d: AppData) {
        let n = UNUserNotificationCenter.current(), s = d.settings
        n.removePendingNotificationRequests(withIdentifiers: ["sunday"] + ids("morning") + ids("care-evening"))
        // Was heute schon erledigt ist, meldet sich heute nicht mehr
        let done = d.checks[Day.today.iso]?.care ?? []
        if s.morningReminder {
            daily("morning", "Wie fit bist du heute?", CarePlan.wake(d.care), s.reminderHour, s.reminderMinute, skip: d.care != nil && done.contains(.morning))
        }
        if d.care?.evening == true {
            daily("care-evening", "Noch kurz ans Waschbecken", "Gesicht waschen und eincremen, dann schlafen.", 21, 0, skip: done.contains(.evening))
        }
        if s.sundayReminder {
            add("sunday", "Dein Wochenreport", "Heute auch beide Seiten fotografieren.", UNCalendarNotificationTrigger(dateMatching: DateComponents(hour: 11, minute: 0, weekday: 1), repeats: true))
        }
        BedtimeNotice.schedule(d)
    }

    /// Jeden Tag zur gleichen Zeit, eingetragen als sieben Wochentage. So lässt sich der heutige auslassen.
    private static func daily(_ id: String, _ title: String, _ body: String, _ hour: Int, _ minute: Int, skip: Bool) {
        let now = Calendar.current.dateComponents([.weekday, .hour, .minute], from: Date())
        let ahead = (now.hour ?? 0, now.minute ?? 0) < (hour, minute)
        for day in 1...7 where !(skip && ahead && day == now.weekday) {
            add("\(id)-\(day)", title, body, UNCalendarNotificationTrigger(dateMatching: DateComponents(hour: hour, minute: minute, weekday: day), repeats: true))
        }
    }

    /// Alle Kennungen einer täglichen Mitteilung, auch die alte ohne Wochentag
    private static func ids(_ id: String) -> [String] { [id] + (1...7).map { "\(id)-\($0)" } }

    static func rest(after seconds: Int, _ next: String) {
        cancelRest()
        guard seconds > 1 else { return }
        add("rest", "Pause vorbei", next, UNTimeIntervalNotificationTrigger(timeInterval: Double(seconds), repeats: false))
    }

    static func cancelRest() {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: ["rest"])
    }

    // MARK: Pflege

    /// Nach dem Training ans Gesicht erinnern. Gleiche Kennung, deshalb gibt es sie nie doppelt.
    static func wash(_ at: Date) {
        cancelWash()
        add("care-workout", "Schweiß runter", "Gesicht waschen und eincremen, dauert zwei Minuten.",
            UNTimeIntervalNotificationTrigger(timeInterval: max(1, at.timeIntervalSinceNow), repeats: false))
    }

    static func cancelWash() {
        let n = UNUserNotificationCenter.current()
        n.removePendingNotificationRequests(withIdentifiers: ["care-workout"])
        n.removeDeliveredNotifications(withIdentifiers: ["care-workout"])
    }

    /// Erledigt, also weg aus der Mitteilungszentrale
    static func clear(_ list: [CareMoment]) {
        var out: [String] = []
        if list.contains(.morning) { out += ids("morning") }
        if list.contains(.evening) { out += ids("care-evening") }
        if !out.isEmpty { UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: out) }
    }
}

/// Eine einzige Datei mit allem: Werte, Trainings und Fotos
struct BackupFile: FileDocument {
    static let type = UTType(exportedAs: "de.nicnocc.ascend.backup", conformingTo: .data)
    static var readableContentTypes: [UTType] { [type, .data] }

    struct Content: Codable {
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

    /// Schaut nur nach, was in der Sicherung steckt
    static func read(_ url: URL) throws -> Content {
        let ok = url.startAccessingSecurityScopedResource()
        defer { if ok { url.stopAccessingSecurityScopedResource() } }
        return try PropertyListDecoder().decode(Content.self, from: Data(contentsOf: url))
    }

    @MainActor
    static func restore(_ c: Content, into store: AppStore) throws {
        for (name, d) in c.photos where !name.contains("/") && !name.contains("..") {
            try d.write(to: PhotoVault.url(name), options: [.atomic, .completeFileProtection])
        }
        guard store.replace(with: c.data) else { throw CocoaError(.fileWriteUnknown) }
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
            while !input.isReadyForMoreMediaData {
                // Bricht iOS das Video ab, zum Beispiel im Hintergrund, wird der Eingang nie wieder frei
                guard writer.status == .writing else { throw writer.error ?? CocoaError(.fileWriteUnknown) }
                try await Task.sleep(for: .milliseconds(5))
            }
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
