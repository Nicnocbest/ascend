import Foundation
import Observation

/// Findet deine Lampen im WLAN, macht sie morgens an und lässt vorher die Sonne aufgehen
@MainActor
@Observable
final class LampService {
    static let shared = LampService()

    enum State: Equatable {
        /// Noch nicht gefragt
        case unknown
        case on, off
        /// Keine Antwort: Lichtschalter aus, anderes WLAN, oder Ascend darf nicht ins lokale Netzwerk
        case silent
        /// Sie antwortet, nimmt aber keine Befehle an. Das stellt man in der WiZ-App um.
        case locked
    }

    private(set) var state = State.unknown
    /// Beim Suchen gefunden
    private(set) var nearby: [Bulb] = []
    private(set) var searching = false

    /// Wen Ascend fragt. In den Tests andere
    @ObservationIgnored var around: () -> [String] = { LampLink.neighbors() }
    @ObservationIgnored private var dawn: Task<Void, Never>?
    @ObservationIgnored private var ring: Date?
    /// Das ganze WLAN absuchen dauert, deshalb nicht dauernd
    @ObservationIgnored private var sought = Date.distantPast

    private var store: AppStore { .shared }
    var chosen: [Bulb] { store.data.settings.lamps ?? [] }

    // MARK: Einrichten

    /// Sucht weiter, solange die Seite offen ist
    func search() async {
        guard !searching else { return }
        searching = true
        defer { searching = false }
        if Demo.isOn { nearby = Demo.lamps; return }
        while !Task.isCancelled {
            for l in await find() {
                if let i = nearby.firstIndex(where: { $0.mac == l.mac }) { nearby[i] = l } else { nearby.append(l) }
            }
            adopt(nearby)
            try? await Task.sleep(for: .seconds(2.5))
        }
    }

    /// Dazu oder wieder weg. Beim Dazunehmen leuchtet sie kurz auf, dann weißt du, welche es ist.
    func choose(_ l: Bulb, _ on: Bool) {
        store.update { d in
            var all = (d.settings.lamps ?? []).filter { $0.mac != l.mac }
            if on { all.append(l) }
            d.settings.lamps = all.isEmpty ? nil : all
        }
        if on { Task { await blink(l) } }
        AlarmService.shared.sync()
    }

    private func blink(_ l: Bulb) async {
        guard !Demo.isOn else { state = .on; return }
        let was = await LampLink.ask([l.host], Wiz.state).first.flatMap { Wiz.read($0.data)?.on }
        guard await send(.white(4000, 100), [l]) else { return }
        for g in [Glow.white(4000, 10), .white(4000, 100)] {
            try? await Task.sleep(for: .milliseconds(700))
            _ = await send(g, [l])
        }
        if was == false {
            try? await Task.sleep(for: .milliseconds(900))
            _ = await send(.off, [l])
        }
    }

    // MARK: Schalten

    /// Der Wecker klingelt: volles Tageslicht. true, sobald eine wirklich leuchtet
    @discardableResult
    func wake() async -> Bool {
        dawn?.cancel()
        guard !chosen.isEmpty else { return false }
        if Demo.isOn { state = Demo.value("-lamp") == "silent" ? .silent : .on; return state == .on }
        guard await send(.day, chosen) else { return false }
        return await look() == true
    }

    /// Leuchtet gerade eine? nil heißt: Keine antwortet
    func look() async -> Bool? {
        let all = await LampLink.ask(chosen.map(\.host), Wiz.state).compactMap { a in Wiz.read(a.data) }.filter { r in r.mac == nil || chosen.contains { $0.mac == r.mac } }
        guard !all.isEmpty else { state = .silent; return nil }
        let on = all.contains { $0.on == true }
        if state != .locked || on { state = on ? .on : .off }
        return on
    }

    /// Für die Seite in den Einstellungen
    func test() async {
        if state == .on { _ = await send(.off, chosen); _ = await look() } else { await wake() }
    }

    /// true: Mindestens eine hat es angenommen
    private func send(_ g: Glow, _ lamps: [Bulb]) async -> Bool {
        var took = false, refused = false, lost: [Bulb] = []
        func round(_ list: [Bulb]) async {
            lost = []
            let todo = list.compactMap { l in Wiz.set(g, l).map { (l, $0) } }
            await withTaskGroup(of: (Bulb, Wiz.Reply?).self) { group in
                for (l, text) in todo { group.addTask { (l, await LampLink.ask([l.host], text).first.flatMap { Wiz.read($0.data) }) } }
                for await (l, r) in group {
                    if let r { if r.error == nil { took = true } else { refused = true } } else { lost.append(l) }
                }
            }
        }
        await round(lamps)
        // Der Router hat ihr vielleicht eine neue Adresse gegeben. Dann einmal im ganzen WLAN nachsehen.
        if !lost.isEmpty, Date().timeIntervalSince(sought) > 20, !Task.isCancelled {
            let gone = lost, all = await find()
            adopt(all)
            let back = all.filter { l in gone.contains { $0.mac == l.mac } }
            if !back.isEmpty { await round(back) }
        }
        if took { if state == .locked || state == .silent { state = .unknown } } else { state = refused ? .locked : .silent }
        return took
    }

    /// Einmal durchs ganze WLAN
    private func find() async -> [Bulb] {
        sought = Date()
        var out: [Bulb] = []
        for a in await LampLink.ask(around(), Wiz.who, tries: 2, wait: 0.9) {
            guard let r = Wiz.read(a.data), let mac = r.mac, let kind = Wiz.kind(r.module) else { continue }
            out.append(Bulb(mac: mac, host: a.host, kind: kind))
        }
        // Neuere sagen im Modell, wie warm und kalt sie können, ältere woanders
        for text in [Wiz.model, Wiz.user] {
            let open = out.filter { $0.cold == nil && ($0.kind == .color || $0.kind == .white) }
            for a in await LampLink.ask(open.map(\.host), text, tries: 2) {
                guard let r = Wiz.read(a.data), r.cold != nil, let i = out.firstIndex(where: { $0.host == a.host }) else { continue }
                (out[i].warm, out[i].cold) = (r.warm, r.cold)
            }
        }
        return out.sorted { $0.mac < $1.mac }
    }

    /// Merkt sich neue Adressen von Lampen, die du schon gewählt hast
    private func adopt(_ all: [Bulb]) {
        let new = chosen.map { l in all.first { $0.mac == l.mac } ?? l }
        if new != chosen { store.update { $0.settings.lamps = new } }
    }

    // MARK: Sonnenaufgang

    /// Vor diesem Klingeln geht die Sonne auf. nil heißt: Morgen klingelt nichts oder die Lampe ist nicht dabei.
    func plan(_ at: Date?) {
        let next = store.data.settings.wake?.dawn == false || chosen.isEmpty ? nil : at.flatMap { $0.timeIntervalSinceNow < 16 * 3600 ? $0 : nil }
        // Damit iOS Ascend bis dahin nicht schlafen legt
        if next == nil { EarTone.shared.stop(.lamp) } else { EarTone.shared.start(.lamp) }
        guard next != ring || next != nil && dawn == nil else { return }
        ring = next
        dawn?.cancel()
        dawn = next.map { at in Task { await rise(at) } }
    }

    /// So oft schaut sie beim Warten auf die Uhr, in Sekunden
    @ObservationIgnored var beat = 20.0

    /// In kleinen Stücken: Schläft Ascend zwischendurch, käme ein langes Warten zu spät zurück
    private func wait(until at: Date) async {
        while !Task.isCancelled, at.timeIntervalSinceNow > 0 { try? await Task.sleep(for: .seconds(min(beat, max(0.05, at.timeIntervalSinceNow)))) }
    }

    private func rise(_ at: Date) async {
        await wait(until: at.addingTimeInterval(-LampDawn.minutes * 60))
        guard !Task.isCancelled, LampDawn.progress(Date(), at) != nil else { return }
        // Brennt sie schon, bist du wach. Dann bleibt sie, wie sie ist.
        guard await look() == false else { return }
        PostureLog.shared.add("Sonnenaufgang beginnt")
        var lit = false
        while let p = LampDawn.progress(Date(), at), !Task.isCancelled {
            // Du hast sie selbst wieder ausgemacht
            if lit, await look() == false { PostureLog.shared.add("Sonnenaufgang abgebrochen, Lampe ist aus"); return }
            if await send(LampDawn.glow(p), chosen) { lit = true }
            guard !Task.isCancelled else { return }
            await wait(until: min(at, Date().addingTimeInterval(LampDawn.step)))
        }
        if !Task.isCancelled { _ = await send(.day, chosen) }
    }
}
