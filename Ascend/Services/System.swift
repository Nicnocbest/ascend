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
        // Beim Zahlen kommt Face ID sowieso, und zu sehen sind dort nur Minuten
        guard PhoneGate.shared.up == nil || tapped else { return }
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
        case warn, sleep, posture, skin, contour, level, wake, head, backup
        var id: String { rawValue }
    }

    var open: Spot?
    /// Die Kamera soll aufgehen, aus der Mitteilung am Morgen oder vom App-Zeichen
    var camera = false
    /// Der Tab Training soll aufgehen
    var training = false
    /// Der Tab Handyzeit soll aufgehen
    var phone = false
}

enum Notifier {
    /// Ganz am Anfang aufrufen, sonst geht das Antippen verloren, wenn die App dafür erst starten muss
    static func listen() {
        let n = UNUserNotificationCenter.current()
        n.delegate = gate
        n.setNotificationCategories(sorts())
    }

    private static let gate = Gate()

    /// Zeigt Mitteilungen auch in der offenen App, öffnet beim Antippen die passende Seite und hakt ab, was du direkt in der Mitteilung antippst
    private final class Gate: NSObject, UNUserNotificationCenterDelegate {
        func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification, withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
            let id = notification.request.identifier
            // Das Ende der Pause siehst und hörst du im Training schon, und was morgens offen ist, steht auf Home. Wer die Anleitung offen hat, braucht keine Erinnerung daran.
            let guided = Thread.isMainThread && MainActor.assumeIsolated { CareRouter.shared.open != nil }
            // Bei der Haltung entscheidet schon der Dienst: Er schickt nur eine, wenn du die Seite nicht offen hast.
            let seen = id == "rest" || id == "task" || id == "posture-lost" || id.hasPrefix("morning") || (guided && CareRouter.moment(id) != nil)
            completionHandler(seen ? [] : notification.request.content.interruptionLevel == .passive ? [.list] : [.banner, .list, .sound])
        }

        func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse, withCompletionHandler completionHandler: @escaping () -> Void) {
            let card = Notifier.card(response.notification), action = response.actionIdentifier
            Task { @MainActor in
                if action == UNNotificationDefaultActionIdentifier {
                    open(card.id)
                } else if let t = News.Todo(rawValue: action) {
                    await AppStore.shared.tick(t, from: card)
                }
                // Erst jetzt darf iOS die App wieder schlafen legen
                completionHandler()
            }
        }

        @MainActor
        private func open(_ id: String) {
            switch id {
            case News.night: Way.shared.open = .sleep
            case News.sick: Way.shared.open = .warn
            case "posture", "posture-lost": Way.shared.open = .posture
            // Die Aufgabe geht beim Öffnen von allein auf
            case "task": break
            case _ where id.hasPrefix("phone"): Way.shared.phone = true
            case "expiry": Way.shared.open = .backup
            case _ where id.hasPrefix("photo"): Way.shared.camera = true
            case _ where id.hasPrefix("bedtime"):
                // Steht das Waschen noch aus, geht erst die Anleitung auf
                let d = AppStore.shared.data
                if Bedtime.washes(d, CarePlan.day(.evening, now: Date())) { CareRouter.shared.tapped("care-evening", d) } else { Way.shared.open = .sleep }
            default: CareRouter.shared.tapped(id, AppStore.shared.data)
            }
        }
    }

    // MARK: Erlaubnis

    static func allow() async -> Bool {
        let ok = (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])) ?? false
        if ok { await planExpiry() }
        return ok
    }

    static func status() async -> UNAuthorizationStatus {
        await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
    }

    static func allowed() async -> Bool {
        let s = await status()
        return s == .authorized || s == .provisional
    }

    /// Bei jedem Öffnen: Texte und Zeiten neu eintragen und wegräumen, was du jetzt selbst siehst
    @MainActor
    static func refresh(_ app: AppStore) async {
        // Sind die Daten noch nicht lesbar, würde das alle Erinnerungen löschen
        guard !Demo.isOn, app.loaded, await allowed() else { return }
        schedule(app.data)
        planExpiry()
        await app.tell()
    }

    // MARK: Eintragen

    /// Einen Tag vor dem Ablauf ans Sichern erinnern. Gleiche Kennung, deshalb gibt es sie nie doppelt.
    @MainActor
    static func planExpiry() {
        let n = UNUserNotificationCenter.current()
        n.removePendingNotificationRequests(withIdentifiers: ["expiry"])
        n.removeDeliveredNotifications(withIdentifiers: ["expiry"])
        guard let end = Install.ends, let at = Expiry.reminder(for: end, now: Date()) else { return }
        let t = Expiry.note(saved: Expiry.safe(AppStore.shared.data.settings.saved, for: end))
        add(Note(id: "expiry", title: t.title, body: t.body, when: .at(at)))
    }

    /// Alles, was noch unterwegs zu iOS ist
    private static let mail = DispatchGroup()

    private static func add(_ n: Note) {
        let c = UNMutableNotificationContent()
        c.title = n.title
        c.body = n.body
        c.categoryIdentifier = sort(n)
        // Leise heißt auch: Der Bildschirm bleibt aus.
        // Dringend gilt nur, wenn die Installation das Recht dazu hat. Mit kostenloser Apple-ID gibt Apple das nicht her, dann zählt sie wie jede andere.
        // Durch „Nicht stören“ kommt sie trotzdem, sobald Ascend dort als erlaubte App steht.
        if n.quiet { c.interruptionLevel = .passive } else { c.sound = .default; if n.urgent { c.interruptionLevel = .timeSensitive } }
        mail.enter()
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: n.id, content: c, trigger: trigger(n.when))) { _ in mail.leave() }
    }

    private static func trigger(_ w: Note.When) -> UNNotificationTrigger? {
        switch w {
        case .now: return nil
        // Ein Termin, der gerade eben vorbei ist, käme nie mehr. Kurz davor wird deshalb nur noch gewartet.
        case let .at(d) where d.timeIntervalSinceNow < 60: return UNTimeIntervalNotificationTrigger(timeInterval: max(1, d.timeIntervalSinceNow), repeats: false)
        case let .at(d): return UNCalendarNotificationTrigger(dateMatching: Calendar.current.dateComponents([.year, .month, .day, .hour, .minute, .second], from: d), repeats: false)
        case let .weekly(day, hour, minute): return UNCalendarNotificationTrigger(dateMatching: DateComponents(hour: hour, minute: minute, weekday: day), repeats: true)
        }
    }

    /// Im Hintergrund kann die App gleich wieder schlafen. Vorher muss alles bei iOS angekommen sein.
    static func settled() async {
        try? await Patience.wait(4) { await withCheckedContinuation { c in mail.notify(queue: .global()) { c.resume() } } }
    }

    /// Nach einer Änderung in den Einstellungen. Was heute schon erledigt ist, kommt aus dem Speicher dazu.
    @MainActor
    static func schedule(_ s: Settings) {
        var d = AppStore.shared.data
        d.settings = s
        schedule(d)
    }

    /// Trägt alles neu ein, was regelmäßig kommt. Nach jedem Haken aufrufen, dann meldet sich nichts, was schon erledigt ist.
    static func schedule(_ d: AppData) {
        let n = UNUserNotificationCenter.current(), l = News.plan(d, now: Date())
        // Gleiche Kennungen ersetzt iOS selbst. Würden sie erst gelöscht, könnte das Löschen die neuen mitnehmen.
        n.removePendingNotificationRequests(withIdentifiers: News.ids.filter { id in !l.contains { $0.id == id } })
        l.forEach(add)
        if d.settings.perfume == false || News.done(d, .perfume, .today) { n.removeDeliveredNotifications(withIdentifiers: News.ids.filter { $0.hasPrefix("perfume") }) }
    }

    // MARK: Neuigkeiten

    /// Was von Ascend gerade in der Mitteilungszentrale liegt
    static func cards() async -> [News.Card] { await UNUserNotificationCenter.current().deliveredNotifications().map(card) }

    private static func card(_ n: UNNotification) -> News.Card {
        News.Card(id: n.request.identifier, day: Day(n.date), title: n.request.content.title, body: n.request.content.body)
    }

    static func show(_ u: News.Update) {
        if !u.drop.isEmpty { UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: u.drop) }
        u.post.forEach(add)
    }

    /// Jede Mischung der Knöpfe ist für iOS eine eigene Sorte. So steht nur da, was noch offen ist.
    private static func sort(_ n: Note) -> String {
        if n.id.hasPrefix("perfume") { return "perfume" }
        return n.buttons.isEmpty ? "" : "todo-" + n.buttons.map(\.rawValue).joined(separator: "-")
    }

    private static func sorts() -> Set<UNNotificationCategory> {
        func button(_ t: News.Todo, _ title: String) -> UNNotificationAction {
            UNNotificationAction(identifier: t.rawValue, title: title, options: t == .photo ? [.foreground] : [], icon: UNNotificationActionIcon(systemImageName: t == .photo ? "camera" : "checkmark"))
        }
        let all: [(News.Todo, String)] = [(.perfume, "Parfüm ist drauf"), (.creatine, "Kreatin genommen"), (.photo, "Foto machen")]
        var out: Set = [UNNotificationCategory(identifier: "perfume", actions: [button(.perfume, "Ist drauf")], intentIdentifiers: [], options: [])]
        for k in 1..<8 {
            let some = all.indices.filter { k >> $0 & 1 == 1 }.map { all[$0] }
            let id = sort(Note(id: "morning", title: "", body: "", buttons: some.map(\.0)))
            out.insert(UNNotificationCategory(identifier: id, actions: some.map(button), intentIdentifiers: [], options: []))
        }
        return out
    }

    // MARK: Training

    static func rest(after seconds: Int, _ next: String) {
        cancelRest()
        guard seconds > 1 else { return }
        add(Note(id: "rest", title: "Pause vorbei", body: next, when: .at(Date().addingTimeInterval(Double(seconds))), urgent: true))
    }

    static func cancelRest() {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: ["rest"])
    }

    // MARK: Haltung

    /// Den Ton hörst du schon im Ohr. Damit das iPhone trotzdem vibriert, spielt die Mitteilung eine lautlose Datei.
    static func slouch(_ angle: Double, buzz: Bool) { posture("Du sitzt krumm", "Kopf \(Int(angle.rounded()))° nach vorn. Kinn zurück, Schultern runter.", buzz: buzz) }

    /// Sonst denkst du, es misst noch
    static func gone() { posture("Haltung wird nicht mehr gemessen", "Zehn Minuten kam nichts von den AirPods. Tipp hier, um weiterzumachen.") }

    /// Wird immer wieder nach hinten geschoben, solange es misst. Kommt sie doch an, läuft Ascend nicht mehr.
    static func lost(_ on: Bool) {
        if on {
            posture("Haltung wird nicht mehr gemessen", "Ascend läuft nicht mehr im Hintergrund. Tipp hier, um weiterzumachen.", id: "posture-lost", after: 300)
        } else {
            UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: ["posture-lost"])
        }
    }

    /// Zum Ausprobieren, ob Ascend bei „Nicht stören“ durchkommt
    static let probe = "probe"
    static func test(after seconds: Double) {
        add(Note(id: probe, title: "Klappt", body: "So meldet sich Ascend, auch bei „Nicht stören“.", when: .at(Date().addingTimeInterval(seconds)), urgent: true))
    }

    private static func posture(_ title: String, _ body: String, id: String = "posture", after seconds: Double? = nil, buzz: Bool = false) {
        let c = UNMutableNotificationContent()
        c.title = title
        c.body = body
        if buzz { c.sound = UNNotificationSound(named: UNNotificationSoundName("leise.wav")) }
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: id, content: c, trigger: seconds.map { UNTimeIntervalNotificationTrigger(timeInterval: $0, repeats: false) }))
    }

    static func unslouch() { UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: ["posture", "posture-lost"]) }

    // MARK: Wecker

    /// Er ist aus, aber die Aufgabe ist noch offen
    static func duty(_ u: Wake.Duty) {
        let t = Wake.call(u.steps)
        add(Note(id: "task", title: t.title, body: t.body, when: .now, urgent: true))
    }

    static func undone() { UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: ["task"]) }

    // MARK: Handyzeit

    /// Kurz vorher und am Ende. Das kommt auch, wenn Ascend nicht mehr läuft.
    static func phone(until end: Date) {
        phoneRings()
        if end.timeIntervalSinceNow > 5 * 60 { add(Note(id: "phone-soon", title: "Noch 2 Minuten", body: "Dann ist deine Handyzeit um.", when: .at(end.addingTimeInterval(-120)))) }
        // Läuft Ascend noch, klingelt es vorher, und die hier wird gestrichen
        add(Note(id: "phone-over", title: "Deine Handyzeit ist um", body: "Mach zu, was du offen hast.", when: .at(end.addingTimeInterval(4)), urgent: true))
    }

    static func phoneRings() {
        let n = UNUserNotificationCenter.current()
        n.removePendingNotificationRequests(withIdentifiers: ["phone-soon", "phone-over"])
        n.removeDeliveredNotifications(withIdentifiers: ["phone-soon", "phone-over"])
    }

    /// Die App ging auf, ohne dass iOS gefragt hat
    static func unlocked() {
        add(Note(id: "phone-broken", title: "Deine Sperre ist aus", body: "In Kurzbefehle fehlt die Automation. Tippe hier, dann richtest du sie wieder ein.", when: .now, urgent: true))
    }

    // MARK: Pflege

    /// Nach dem Training ans Gesicht erinnern. Gleiche Kennung, deshalb gibt es sie nie doppelt.
    static func wash(_ at: Date) {
        cancelWash()
        add(Note(id: "care-workout", title: "Schweiß runter", body: "Gesicht waschen und eincremen, dauert zwei Minuten.", when: .at(at), quiet: News.asleep(at)))
    }

    static func cancelWash() {
        let n = UNUserNotificationCenter.current()
        n.removePendingNotificationRequests(withIdentifiers: ["care-workout"])
        n.removeDeliveredNotifications(withIdentifiers: ["care-workout"])
    }

    /// Erledigt, also weg aus der Mitteilungszentrale
    static func clear(_ list: [CareMoment]) {
        let gone = News.ids.filter { id in CareRouter.moment(id).map(list.contains) == true }
        if !gone.isEmpty { UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: gone) }
    }
}

extension AppStore {
    /// Direkt in der Mitteilung abgehakt, ohne die App zu öffnen. Der Haken gilt für den Tag, an dem sie kam.
    func tick(_ t: News.Todo, from card: News.Card) async {
        refreshDay()
        if t == .photo { Way.shared.camera = true }
        guard loaded, t != .photo else { return }
        update { News.tick(&$0, t, on: card.day) }
        save()
        Notifier.schedule(data)
        // Mit dem Antippen ist die Mitteilung weg. Ist noch etwas offen, bleibt der Rest leise liegen.
        await tell(tapped: card)
    }

    /// Vom App-Zeichen aus abgehakt, gilt für heute
    func tick(_ t: News.Todo) {
        refreshDay()
        guard loaded else { return }
        let day = today
        update { News.tick(&$0, t, on: day) }
        save()
        Notifier.schedule(data)
        Task { await tell() }
    }

    /// Bringt die Mitteilungszentrale auf den Stand der Daten: deine Nacht, eine Warnung, und was morgens noch offen ist
    /// rose: Du hast gerade den Wecker ausgemacht, also bist du wach
    func tell(tapped: News.Card? = nil, rose: Bool = false) async {
        let cards = await Notifier.cards() + [tapped].compactMap { $0 }, may = await Notifier.allowed(), stirred = rose ? [] : await moves()
        // Solange die Aufgabe vom Wecker offen ist, fängt der Morgen noch nicht an
        guard loaded, rose || Wake.duty(data, now: Date()) == nil else { return }
        // Ab hier ohne Pause bis zum Speichern, sonst käme bei zwei Meldungen kurz hintereinander alles doppelt.
        // Beim Öffnen ist die App einen Moment lang weder im Hintergrund noch ganz da. Das zählt schon als offen.
        let now = Date(), day = Day(now), open = UIApplication.shared.applicationState != .background
        guard open || may || rose else { return }
        let awake = rose || Rise.awake(data, now: now, unlocked: UIApplication.shared.isProtectedDataAvailable, moves: stirred)
        let u = News.update(data, now: now, open: open, awake: awake, cards: cards)
        if u.warned || u.up != nil || u.told && data.told != day {
            update { d in
                if u.told { d.told = day }
                if u.warned { d.warned = day }
                if let at = u.up { d.up = Up(day: day, at: at) }
            }
            save()
        }
        // Ab jetzt stehen Parfüm und Foto fest, und die leise Mitteilung von heute braucht es nicht mehr
        if u.up != nil, may { Notifier.schedule(data) }
        Notifier.show(u)
        await Notifier.settled()
        // Der Morgen ist noch offen: bald nochmal nachsehen
        Background.shared.later()
    }

    /// Wann du dich seit dem Aufwachen bewegt hast. Zählt nur, solange noch offen ist, ob du schon auf bist.
    private func moves() async -> [Date] {
        let now = Date(), day = Day(now)
        guard loaded, !Demo.isOn, News.waits(data), Rise.known(data, day) == nil, Rise.hours.contains(Calendar.current.component(.hour, from: now)), let up = Rise.woke(data, day) else { return [] }
        return await HealthService.shared.moves(since: up, now)
    }
}

/// Eine einzige Datei mit allem: Werte, Trainings und Fotos
struct BackupFile: FileDocument {
    static let type = UTType(exportedAs: "de.nicnocc.ascend.backup", conformingTo: .data)
    static var readableContentTypes: [UTType] { [type, .data] }

    /// Gespeichert: Merken, und die Erinnerung daran ist erledigt
    @MainActor
    static func done(_ store: AppStore) {
        store.update { $0.settings.saved = Date() }
        Notifier.planExpiry()
    }

    struct Content: Codable {
        var data: AppData
        /// Auch die Scans vom Kopf, mit Vorsatz am Namen
        var photos: [String: Data]
    }

    private static let head = "kopf-"

    var raw: Data

    @MainActor
    init(_ store: AppStore) throws {
        var photos: [String: Data] = [:]
        for f in store.data.faces.map(\.file) + (store.data.skin ?? []).map(\.file) { if let d = try? Data(contentsOf: PhotoVault.url(f)) { photos[f] = d } }
        for h in store.data.heads ?? [] { if let d = try? Data(contentsOf: HeadVault.url(h.file)) { photos[Self.head + h.file] = d } }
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
            let to = name.hasPrefix(head) ? HeadVault.url(String(name.dropFirst(head.count))) : PhotoVault.url(name)
            try d.write(to: to, options: [.atomic, .completeFileProtection])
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
