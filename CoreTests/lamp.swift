import Foundation

/// Die Lampe: was Ascend ihr schickt, was sie antwortet und wie die Sonne aufgeht
func testLamp() {
    func dict(_ s: String?) -> [String: Any] { s.flatMap { try? JSONSerialization.jsonObject(with: Data($0.utf8)) as? [String: Any] } ?? [:] }
    func params(_ s: String?) -> [String: Any] { dict(s)["params"] as? [String: Any] ?? [:] }
    func n(_ p: [String: Any], _ k: String) -> Int? { (p[k] as? NSNumber)?.intValue }
    let color = Lamp(mac: "a8bb50000001", host: "192.168.1.20", kind: .color, warm: 2200, cold: 6500), white = Lamp(mac: "a8bb50000002", host: "192.168.1.21", kind: .white, warm: 2700, cold: 5000)
    let dim = Lamp(mac: "a8bb50000003", host: "192.168.1.22", kind: .dim), plug = Lamp(mac: "a8bb50000004", host: "192.168.1.23", kind: .plug)

    for q in [Wiz.state, Wiz.who, Wiz.model, Wiz.user] { check((dict(q)["method"] as? String)?.hasPrefix("get") == true && dict(q)["params"] is [String: Any], "Frage: \(q)") }
    check(Wiz.set(.day, color) == #"{"method":"setPilot","params":{"state":true,"temp":6500,"dimming":100}}"#, Wiz.set(.day, color) ?? "")
    check(n(params(Wiz.set(.day, white)), "temp") == 5000, "Kälter, als sie kann, würde sie ablehnen")
    check(params(Wiz.set(.day, dim)).keys.sorted() == ["dimming", "state"] && params(Wiz.set(.day, plug)).keys.sorted() == ["state"], "Nur, was sie versteht")
    let red = params(Wiz.set(.color(255, 10, 0, 3), color))
    check(n(red, "r") == 255 && n(red, "g") == 10 && n(red, "b") == 0 && n(red, "w") == 0 && n(red, "dimming") == 10, "Rot, und nie unter zehn Prozent: \(red)")
    check(n(params(Wiz.set(.color(255, 10, 0, 30), white)), "temp") == 2700 && Wiz.set(.color(255, 10, 0, 30), plug) == nil, "Ohne Farben das wärmste Weiß, die Steckdose wartet")
    check(Wiz.set(.off, plug) == #"{"method":"setPilot","params":{"state":false}}"#, "Aus")

    // Antworten, wie sie echte Lampen schicken
    func read(_ s: String) -> Wiz.Reply? { Wiz.read(Data(s.utf8)) }
    let on = read(#"{"method":"getPilot","env":"pro","result":{"mac":"a8bb50000001","rssi":-58,"src":"","state":true,"sceneId":0,"temp":6500,"dimming":100}}"#)
    check(on?.on == true && on?.mac == "a8bb50000001" && on?.dimming == 100 && on?.error == nil, "Leuchtet: \(String(describing: on))")
    check(read(#"{"method":"getPilot","result":{"mac":"a","state":false}}"#)?.on == false && read(#"{"method":"setPilot","result":{"success":true}}"#)?.ok == true, "Aus und angenommen")
    let locked = read(#"{"method":"setPilot","env":"pro","error":{"code":-32602,"message":"Invalid params","sigTs":1790441723},"hmac":"x"}"#)
    check(locked?.error == -32602 && locked?.ok == false, "Gesperrt")
    let who = read(#"{"method":"getSystemConfig","env":"pro","result":{"mac":"a8bb50000001","homeId":1,"moduleName":"ESP01_SHRGB1C_31","fwVersion":"1.25.0"}}"#)
    check(Wiz.kind(who?.module) == .color && Wiz.kind("ESP21_SHTW_01") == .white && Wiz.kind("ESP05_SHDW_21") == .dim && Wiz.kind("ESP10_SOCKET_06") == .plug && Wiz.kind(nil) == .dim && Wiz.kind("ESP01_SWITCH_01") == nil && Wiz.kind("ESP25_SHORGB_01") == .color, "Welche Art")
    let range = read(#"{"method":"getModelConfig","result":{"ps":1,"cctRange":[2200,2700,4800,6500]}}"#), older = read(#"{"method":"getUserConfig","result":{"extRange":[2200,6500],"whiteRange":[2700,6500]}}"#)
    check(range?.warm == 2200 && range?.cold == 6500 && older?.warm == 2200 && older?.cold == 6500, "Von warm bis kalt")
    for s in ["", "{", "[]", "7", #"{"method":7}"#, #"{"result":{}}"#, "\u{0}\u{1}"] { check(read(s) == nil, "Müll: \(s)") }
    check(read(#"{"method":"getPilot","result":{"state":"ja","dimming":"viel","cctRange":["a"]}}"#)?.on == nil, "Unsinn in den Werten")

    // Wen Ascend im WLAN fragt
    let near = Wiz.neighbors("192.168.178.42", "255.255.255.0")
    check(near.count == 253 && near.first == "192.168.178.1" && near.last == "192.168.178.254" && !near.contains("192.168.178.42"), "Alle bis auf dich: \(near.count)")
    let big = Wiz.neighbors("10.1.2.3", "255.255.0.0"), small = Wiz.neighbors("172.20.10.2", "255.255.255.240")
    check(big.count == 253 && big.allSatisfy { $0.hasPrefix("10.1.2.") } && small.count == 13 && small.last == "172.20.10.14", "Große Netze nur rundherum, kleine ganz: \(big.count), \(small.count)")
    check(Wiz.neighbors("", "").isEmpty && Wiz.neighbors("1.2.3", "255.255.255.0").isEmpty && Wiz.neighbors("1.2.3.4", "255.255.255.255").isEmpty && Wiz.neighbors("1.2.3.4", "255.255.255.254").isEmpty && Wiz.neighbors("300.1.1.1", "255.255.255.0").isEmpty, "Ohne WLAN niemand")

    // Sonnenaufgang
    func light(_ g: Glow) -> Int { switch g { case .off: return 0; case let .white(_, p), let .color(_, _, _, p): return p } }
    let l = (0...100).map { LampDawn.glow(Double($0) / 100) }
    check(l[0] == .color(255, 10, 0, 10) && l[100] == .day, "Von Dunkelrot bis Tageslicht: \(l[0]), \(l[100])")
    check(zip(l, l.dropFirst()).allSatisfy { light($0) <= light($1) && light($1) - light($0) <= 3 }, "Wird nur heller, und nie mit einem Ruck")
    check(l.prefix(50).allSatisfy { if case .color = $0 { return true } else { return false } } && l.suffix(40).allSatisfy { if case .white = $0 { return true } else { return false } }, "Erst Farben, dann Weiß")
    check(light(l[50]) < 40 && LampDawn.glow(-1) == l[0] && LampDawn.glow(7) == l[100], "In der Mitte noch gedämpft")
    let kelvin = l.compactMap { if case let .white(k, _) = $0 { return k } else { return nil } }
    check(kelvin == kelvin.sorted() && kelvin.first! >= 2200, "Das Weiß wird nur kälter")
    let ring = Date(timeIntervalSince1970: 1_800_000_000)
    check(LampDawn.progress(ring - 1201, ring) == nil && LampDawn.progress(ring - 1200, ring) == 0 && LampDawn.progress(ring - 600, ring) == 0.5 && LampDawn.progress(ring, ring) == nil, "Zwanzig Minuten lang")
    check(LampDawn.glow(0.9).bright && !LampDawn.glow(0.5).bright && !Glow.off.bright, "Wann die Steckdose angeht")
}
