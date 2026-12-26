import Foundation
import Glibc

/// Eine nachgebaute WiZ-Lampe. Sie hängt an einer eigenen Adresse auf diesem Rechner und antwortet wie die echten.
final class FakeLamp: @unchecked Sendable {
    static let port: UInt16 = 48899
    let mac: String, module: String?
    private let lock = NSLock()
    private var fd: Int32 = -1
    private(set) var host: String
    /// Was sie gerade zeigt
    private var on_ = false, p_: [String: Int] = [:], log_: [String] = [], locked_ = false, deaf_ = 0, dead_ = false
    var on: Bool { get { lock.withLock { on_ } } set { lock.withLock { on_ = newValue } } }
    var show: [String: Int] { lock.withLock { p_ } }
    var log: [String] { lock.withLock { log_ } }
    /// Nimmt nur unterschriebene Befehle an
    var locked: Bool { get { lock.withLock { locked_ } } set { lock.withLock { locked_ = newValue } } }
    /// So viele Nachrichten gehen verloren
    var deaf: Int { get { lock.withLock { deaf_ } } set { lock.withLock { deaf_ = newValue } } }
    /// Lichtschalter aus
    var dead: Bool { get { lock.withLock { dead_ } } set { lock.withLock { dead_ = newValue; if newValue { on_ = false } } } }

    init(_ host: String, _ mac: String, _ module: String?) {
        (self.host, self.mac, self.module) = (host, mac, module)
        open()
    }

    /// Der Router vergibt eine andere Adresse
    func move(_ to: String) { lock.withLock { close(fd); fd = -1; host = to }; open() }

    private func open() {
        let s = socket(AF_INET, Int32(SOCK_DGRAM.rawValue), 0)
        var a = sockaddr_in()
        a.sin_family = sa_family_t(AF_INET); a.sin_port = Self.port.bigEndian; inet_pton(AF_INET, host, &a.sin_addr)
        var yes: Int32 = 1
        setsockopt(s, SOL_SOCKET, SO_REUSEADDR, &yes, 4)
        let ok = withUnsafePointer(to: &a) { $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { bind(s, $0, socklen_t(MemoryLayout<sockaddr_in>.size)) } }
        precondition(ok == 0, "Adresse \(host) ist schon vergeben")
        lock.withLock { fd = s }
        Thread.detachNewThread { [self] in
            var buffer = [UInt8](repeating: 0, count: 4096)
            while true {
                var from = sockaddr_in(), size = socklen_t(MemoryLayout<sockaddr_in>.size)
                let n = withUnsafeMutablePointer(to: &from) { $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { recvfrom(s, &buffer, 4096, 0, $0, &size) } }
                guard n > 0, lock.withLock({ fd == s }) else { return }
                guard let r = answer(String(decoding: buffer[0..<n], as: UTF8.self)) else { continue }
                _ = Array(r.utf8).withUnsafeBytes { d in withUnsafePointer(to: &from) { $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { sendto(s, d.baseAddress, d.count, 0, $0, size) } } }
            }
        }
    }

    private func answer(_ s: String) -> String? {
        lock.withLock {
            if dead_ { return nil }
            if deaf_ > 0 { deaf_ -= 1; return nil }
            guard let j = try? JSONSerialization.jsonObject(with: Data(s.utf8)) as? [String: Any], let m = j["method"] as? String else { return nil }
            func out(_ r: String) -> String { #"{"method":"\#(m)","env":"pro","result":\#(r)}"# }
            switch m {
            case "getPilot": return out(#"{"mac":"\#(mac)","rssi":-60,"state":\#(on_),"dimming":\#(p_["dimming"] ?? 100)}"#)
            case "getSystemConfig": return out(#"{"mac":"\#(mac)","homeId":1,\#(module.map { #""moduleName":"\#($0)","# } ?? "")"fwVersion":"1.25.0"}"#)
            case "getModelConfig": return module?.contains("TW") == true ? out(#"{"cctRange":[2700,2700,5000,5000]}"#) : module?.contains("RGB") == true ? out(#"{"cctRange":[2200,2700,6500,6500]}"#) : #"{"method":"getModelConfig","env":"pro","error":{"code":-32601,"message":"Method not found"}}"#
            case "setPilot":
                if locked_ { return #"{"method":"setPilot","env":"pro","error":{"code":-32602,"message":"Invalid params"},"hmac":"x"}"# }
                log_.append(s)
                let p = j["params"] as? [String: Any] ?? [:]
                // Kälter, als sie kann, lehnt sie ab
                if let t = (p["temp"] as? NSNumber)?.intValue, module?.contains("TW") == true, t > 5000 { return #"{"method":"setPilot","error":{"code":-32602,"message":"Invalid params"}}"# }
                on_ = (p["state"] as? NSNumber)?.boolValue ?? on_
                p_ = p.compactMapValues { ($0 as? NSNumber)?.intValue }
                return out(#"{"success":true}"#)
            default: return nil
            }
        }
    }
}

/// Die Lampe allein: finden, wählen, einschalten, Sonnenaufgang
@MainActor func lamps() async {
    let store = AppStore.shared, s = LampService.shared
    LampLink.port = FakeLamp.port
    s.beat = 0.01
    s.around = { (2...12).map { "127.0.0.\($0)" } }
    let color = FakeLamp("127.0.0.2", "a8bb50000001", "ESP01_SHRGB1C_31"), white = FakeLamp("127.0.0.3", "a8bb50000002", "ESP21_SHTW_01")
    let old = FakeLamp("127.0.0.4", "a8bb50000003", nil), plug = FakeLamp("127.0.0.5", "a8bb50000004", "ESP10_SOCKET_06")
    _ = FakeLamp("127.0.0.6", "a8bb50000005", "ESP01_SWITCH_01")
    @MainActor func pause(_ seconds: Double = 0.06) async { try? await Task.sleep(for: .seconds(seconds)) }

    print("L1. Suchen und wählen")
    white.deaf = 1
    let hunt = Task { await s.search() }
    for _ in 0..<60 where s.nearby.count < 4 { await pause(0.1) }
    hunt.cancel()
    check(s.nearby.map(\.kind) == [.color, .white, .dim, .plug], "Findet alle, den Schalter nicht: \(s.nearby.map(\.kind))")
    check(s.nearby.first?.cold == 6500 && s.nearby.dropFirst().first?.cold == 5000 && s.nearby.first?.host == "127.0.0.2", "Kennt ihr Weiß: \(s.nearby)")
    guard s.nearby.count == 4 else { return }
    let (c, w, o, p) = (s.nearby[0], s.nearby[1], s.nearby[2], s.nearby[3])
    s.choose(c, true)
    await pause(3)
    check(store.data.settings.lamps == [c] && color.log.count == 4 && !color.on, "Blinkt und ist danach wieder aus: \(color.log.count), \(color.on)")

    print("L2. Einschalten")
    var ok = await s.wake()
    check(ok && color.on && color.show["temp"] == 6500 && color.show["dimming"] == 100 && s.state == .on, "Tageslicht: \(color.show)")
    s.choose(w, true); s.choose(o, true); s.choose(p, true)
    await pause(3.4)
    ok = await s.wake()
    check(ok && white.on && white.show["temp"] == 5000 && old.on && plug.on, "Alle vier, jede so, wie sie es kann: \(white.show) \(old.on) \(plug.on)")
    color.on = false; color.deaf = 3
    ok = await s.wake()
    check(ok && color.on, "Auch, wenn Nachrichten verloren gehen")
    for l in [w, o, p] { s.choose(l, false) }
    check(store.data.settings.lamps == [c], "Wieder nur eine")

    print("L3. Wenn etwas nicht geht")
    color.on = false; color.locked = true
    ok = await s.wake()
    check(!ok && s.state == .locked, "Gesperrt: \(s.state)")
    color.locked = false
    color.dead = true
    ok = await s.wake()
    check(!ok && s.state == .silent, "Lichtschalter aus: \(s.state)")
    color.dead = false
    ok = await s.wake()
    check(ok && s.state == .on, "Und wieder da: \(s.state)")
    color.move("127.0.0.9"); jump(1)
    ok = await s.wake()
    check(ok && store.data.settings.lamps?.first?.host == "127.0.0.9", "Neue Adresse vom Router: \(store.data.settings.lamps?.first?.host ?? "")")
    check(store.data.settings.lamps?.count == 1, "Bleibt dieselbe Lampe")

    print("L4. Sonnenaufgang")
    color.on = false
    var ring = Date().addingTimeInterval(25 * 60)
    var n = color.log.count
    s.plan(ring)
    await pause(0.2)
    check(color.log.count == n && !color.on, "Noch ist es dunkel")
    jump(5.1); await pause(0.4)
    check(color.on && color.show["r"] == 255 && (color.show["g"] ?? 99) < 20 && color.show["dimming"] == 10, "Dunkelrot: \(color.show)")
    s.plan(ring); await pause()
    jump(10); await pause(0.4)
    let half = color.show["dimming"] ?? 0
    check(half > 15 && half < 60, "Heller: \(color.show)")
    jump(8); await pause(0.4)
    check(color.show["temp"] != nil && (color.show["dimming"] ?? 0) > half, "Weiß: \(color.show)")
    jump(2.1); await pause(0.5)
    check(color.show["temp"] == 6500 && color.show["dimming"] == 100, "Tageslicht, wenn es klingelt: \(color.show)")
    n = color.log.count
    jump(5); await pause(0.3)
    check(color.log.count == n, "Danach fasst er sie nicht mehr an")

    ring = Date().addingTimeInterval(30 * 60)
    color.on = true; n = color.log.count
    s.plan(ring); jump(12); await pause(0.3)
    check(color.log.count == n, "Brennt sie schon, bist du wach")
    color.on = false
    ring = Date().addingTimeInterval(30 * 60)
    s.plan(ring); jump(12); await pause(0.3)
    check(color.on, "Geht auf")
    color.on = false; n = color.log.count
    jump(3); await pause(0.3); jump(3); await pause(0.3)
    check(!color.on && color.log.count == n, "Selbst ausgemacht: Sie bleibt aus")
    ring = Date().addingTimeInterval(30 * 60)
    s.plan(ring); await pause(); s.plan(nil); jump(15); await pause(0.3)
    check(!color.on, "Wecker aus, kein Sonnenaufgang")
    store.update { $0.settings.wake = Wake(dawn: false) }
    s.plan(ring); jump(5); await pause(0.3)
    check(!color.on, "Abgeschaltet")
    store.update { $0.settings.wake = nil }

    print("L5. Der Wecker und die Lampe")
    await wake(color)
    s.plan(nil)
    store.update { $0.settings.lamps = nil }
}
