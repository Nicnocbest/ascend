import AVFoundation
import CoreMotion
import Foundation

enum Demo { static let isOn = false; static func value(_ k: String) -> String? { nil } }

var bad = 0, good = 0
@MainActor func check(_ ok: Bool, _ what: @autoclosure () -> String, line: Int = #line) { if ok { good += 1 } else { bad += 1; print("    FEHLER Zeile \(line): \(what())") } }
func wait(_ s: Double) async { try? await Task.sleep(for: .seconds(s)) }
/// Wartet, bis es so weit ist, und gibt zurück, wie lange das gedauert hat
@MainActor func until(_ most: Double = 8, _ ok: () -> Bool) async -> Double {
    let from = CACurrentMediaTime()
    while !ok(), CACurrentMediaTime() - from < most { await wait(0.01) }
    return CACurrentMediaTime() - from
}
var world: World.State { World.shared.now }
func lay(_ f: (inout World.State) -> Void) { World.shared.change { f(&$0) } }

@MainActor func run() async {
    let kaputt = ProcessInfo.processInfo.environment["OHNE"] != nil
    if kaputt {
        print("Ohne das Gelernte")
        let m = ScanModel(.pants); m.begin()
        _ = await until { m.now.trouble != nil }
        check(m.now.trouble == .broken && m.now.hit == nil, "Wird behandelt wie eine kaputte Kamera")
        m.end(); await wait(0.5); check(!world.running, "Und geht aus")
        return
    }

    print("1. Hose")
    let a = ScanModel(.pants)
    a.fit(CGSize(width: 323, height: 440)); a.begin()
    let on = await until { a.now.live }
    check(a.now.live && a.now.torch == false && on < 1, "Bild ist da nach \(on) s")
    check(world.preset == "photo" && world.zoom == 1 && world.types == 0 && world.rotated && !world.near, "Ganzes Bild, keine Striche: \(world.preset) \(world.zoom)")
    await wait(1); check(a.now.sure == 0 && a.now.hit == nil, "Boden")
    let n = world.looks; await wait(2); let per = Double(world.looks - n) / 2
    check(per > 5 && per < 8, "Etwa sieben Bilder pro Sekunde: \(per)")
    lay { $0.pants = true }; await wait(0.6); check(a.now.sure > 0.15 && a.now.sure < 0.9, "Füllt sich: \(a.now.sure)")
    let t = await until { a.now.hit != nil }
    check(a.now.hit == ScanFlow.Hit() && t < 1.5, "Gefunden nach noch \(t) s")
    a.shine(); _ = await until { world.torch > 0 }

    print("2. Weiter zum Strichcode, die alte Ansicht geht erst danach")
    lay { $0.pants = false }
    let b = ScanModel(.code("4012345678901"))
    b.begin(); await wait(0.35); a.end(soon: true)
    let quick = await until { b.now.live }
    check(b.now.live && quick < 0.3 && world.starts == 1 && world.stops == 0, "Läuft durch: \(world.starts) mal an, \(world.stops) mal aus")
    check(world.preset == "1080" && world.zoom > 2 && world.zoom < 4 && world.near && world.types == 7, "Nah dran, nur was die Kamera kann: \(world.zoom), \(world.types) Arten")
    await wait(1); check(world.running && a.now.hit != nil, "Das Ende vom ersten macht sie nicht aus")
    lay { $0.codes = [.init(.ean13, "4012345678901", 0.95)] }; await wait(0.4); check(b.now.hit == nil, "Am Rand zählt nicht")
    lay { $0.codes = [.init(.ean13, "9999999999994")] }; _ = await until { b.now.wrong }; check(b.now.wrong && b.now.hit == nil, "Ein anderer")
    lay { $0.codes = [.init(.qr, "https://a.de", 0.5), .init(.ean13, "9999999999994", 0.6), .init(.ean13, "4012345678901", 0.4, 0.4)] }
    let hit = await until { b.now.hit != nil }
    check(b.now.hit?.code == "4012345678901" && hit < 0.3, "Der richtige zwischen anderen, nach \(hit) s")
    b.end(soon: true); await wait(0.2); check(world.running, "Einen Moment bleibt sie noch an")
    let off = await until { !world.running }; check(!world.running && off < 1, "Dann ist sie aus")
    check(world.torch == 0 && CMMotionManager.active == 0, "Taschenlampe und Bewegung auch")

    print("3. Neu öffnen, ohne gemerkten")
    lay { $0.codes = [.init(.qr, "https://a.de", 0.5), .init(.ean8, "96385074", 0.6)] }
    let c = ScanModel(.code(nil)); c.begin(); _ = await until { c.now.hit != nil }
    check(c.now.hit?.code == "96385074", "Die Nummer der Ware geht vor: \(c.now.hit?.code ?? "nichts")"); c.end(); _ = await until { !world.running }
    lay { $0.codes = [] }

    print("4. Taschenlampe")
    let d = ScanModel(.pants); d.begin(); _ = await until { d.now.live }
    d.shine(); await wait(0.2); check(d.now.torch == true && world.torch == 0.8, "An: \(world.torch)")
    let e = ScanModel(.code(nil)); e.begin(); d.end(soon: true); _ = await until { e.now.live }; await wait(0.2)
    check(e.now.torch == true && world.torch == 0.3, "Bleibt beim nächsten Schritt an, aber schwächer: \(world.torch)")
    e.shine(); await wait(0.2); check(e.now.torch == false && world.torch == 0, "Aus")

    print("5. Anruf")
    AVCaptureSession.current?.interrupt(true); await wait(0.2); check(e.now.trouble == .taken && !e.now.live, "Belegt")
    AVCaptureSession.current?.interrupt(false); _ = await until { e.now.live }; check(e.now.live && e.now.trouble == nil, "Geht danach von selbst weiter")
    AVCaptureSession.current?.interrupt(true, why: .videoDeviceNotAvailableInBackground); await wait(0.2); check(e.now.trouble == nil, "Im Hintergrund ist das normal")
    AVCaptureSession.current?.interrupt(false); await wait(0.5)
    AVCaptureSession.current?.interrupt(true, why: .videoDeviceNotAvailableDueToSystemPressure); await wait(0.2); check(e.now.trouble == .hot, "Zu warm")
    AVCaptureSession.current?.interrupt(false); _ = await until { e.now.live }
    e.end(); _ = await until { !world.running }
    AVCaptureSession.current?.interrupt(true); AVCaptureSession.current?.interrupt(false); await wait(0.8)
    check(!world.running && e.now.trouble == nil, "Ist niemand da, bleibt sie aus")

    print("6. Bewegung")
    let f = ScanModel(.pants); f.begin(); await wait(3); let still = f.now.pulse
    lay { $0.walks = true }; await wait(5); check(still == 0 && f.now.pulse >= 1 && f.now.pulse <= 2, "Liegen \(still), gehen \(f.now.pulse)")
    lay { $0.walks = false }

    print("7. Vision antwortet nicht mehr")
    lay { $0.blind = true }; _ = await until { f.now.trouble != nil }; check(f.now.trouble == .broken, "Wie kaputt")
    lay { $0.blind = false }; _ = await until { f.now.trouble == nil }; check(f.now.live, "Und wieder da")
    lay { $0.light = 2; $0.pants = true }; await wait(2.5); check(f.now.hit == nil && f.now.dark && f.now.sure == 0, "Schwarz ist nie eine Hose")
    lay { $0.light = 120 }; _ = await until { f.now.hit != nil }; check(f.now.hit != nil, "Mit Licht schon"); lay { $0.pants = false }
    f.end(); _ = await until { !world.running }

    print("8. Kein Bild")
    lay { $0.mute = true }
    let starts = world.starts
    let g = ScanModel(.pants); g.begin(); await wait(7); check(g.now.trouble == nil && world.starts == starts + 2, "Versucht es von allein nochmal")
    _ = await until { g.now.trouble != nil }; check(g.now.trouble == .broken, "Dann sagt es Bescheid")
    lay { $0.mute = false }; _ = await until { g.now.live }; check(g.now.live && g.now.trouble == nil, "Kommt doch noch eins, geht es weiter")
    g.end(); _ = await until { !world.running }

    print("9. Ansicht weg, ohne sich zu melden")
    var h: ScanModel? = ScanModel(.pants); h?.begin(); _ = await until { h?.now.live == true }
    weak var gone = h; h = nil; _ = await until { gone == nil && !world.running }
    check(gone == nil && !world.running && CMMotionManager.active == 0, "Kamera ist trotzdem aus")

    print("10. Schnell hin und her")
    var s: UInt64 = 3
    func roll(_ n: Int) -> Int { s = s &* 6364136223846793005 &+ 1442695040888963407; return Int(s >> 40) % n }
    var open: [ScanModel] = []
    for _ in 0..<160 {
        switch roll(5) {
        case 0, 1: let m = ScanModel(roll(2) == 0 ? .pants : .code(nil)); m.begin(); open.append(m)
        case 2: if !open.isEmpty { open.remove(at: roll(open.count)).end(soon: roll(2) == 0) }
        case 3: if let m = open.last { m.end(); m.begin() }
        default: open.last?.shine()
        }
        await wait(Double(roll(9)) * 0.02)
    }
    let final = ScanModel(.pants); final.begin(); _ = await until { final.now.live }
    check(final.now.live && world.preset == "photo" && world.zoom == 1 && world.types == 0, "Der Letzte bekommt sie, richtig eingestellt: \(world.preset) \(world.zoom)")
    for m in open { m.end() }
    await wait(1); check(world.running && final.now.live, "Die anderen können sie ihm nicht wegnehmen")
    final.end(soon: true); _ = await until { !world.running }; await wait(0.5)
    check(!world.running && world.torch == 0 && CMMotionManager.active == 0, "Am Ende ist alles aus")

    print("11. Verboten")
    lay { $0.allowed = false }
    let v = ScanModel(.pants); v.begin(); _ = await until { v.now.trouble != nil }; check(v.now.trouble == .denied && !world.running, "Sagt es und bleibt aus"); v.end()
    lay { $0.allowed = true }
    check(world.problems.isEmpty, "Falsch bedient: \(Set(world.problems))")
}

setbuf(stdout, nil)
Task { @MainActor in
    await run()
    print(bad == 0 ? "\(good) Prüfungen ok" : "\(bad) von \(good + bad) fehlgeschlagen")
    exit(bad == 0 ? 0 : 1)
}
RunLoop.main.run()
