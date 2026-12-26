import Foundation
struct FakeImage { var cgImage: Int? { nil } }
enum PhotoVault { static func delete(_ f: String) {}; static func image(_ f: String) -> FakeImage? { nil }; static func save(_ i: Int) throws -> String { "" } }
enum Img { static func flip(_ i: Int) -> Int? { nil } }
enum Install { static let ends: Date? = nil }
@MainActor final class Background { static let shared = Background(); func later() {} }
@MainActor final class HealthService { static let shared = HealthService(); func moves(since: Date, _ now: Date) async -> [Date] { [] } }
enum BustStage { enum Look { case idle, good, bent, warned } }
enum Demo { static let isOn = false; static let lamps: [Bulb] = []; static let hears = true; static var today: Day? { nil }; static var now: Date { Date() }; static func value(_ k: String) -> String? { nil }; static func data(today: Day) -> AppData { AppData(startDay: today) }
  @MainActor static var head: HeadSensor? { Script.shared }
  @MainActor static var nodder: HeadSensor? { Script.nod }
  @MainActor static func hurry(_ f: inout NodFlow) {} }

/// Kopf nach Drehbuch. Zehnmal so schnell wie echt.
@MainActor final class Script: HeadSensor {
  static let shared = Script()
  /// Der fürs Nicken, der andere gehört der Haltung
  static let nod = Script()
  var onSample: ((HeadSample) -> Void)?
  var onLink: ((Bool) -> Void)?
  var denied = false
  /// nil: Die AirPods sind draußen
  var angle: Double? = 0
  /// Zur Schulter
  var side = 0.0
  /// Nickt oder schüttelt ab jetzt so oft
  var move: (kind: Character, n: Int, at: Double)?
  func nod(_ n: Int = 1) { move = ("n", n, t + 0.7) }
  func shake() { move = ("s", 1, t + 0.7) }
  private var last: (a: Double, yaw: Double)?
  private(set) var running = false
  /// So viel Zeit wurde gemeldet, seit start
  var sent = 0.0, t = 0.0
  private var clock: Timer?
  func start() {
    guard clock == nil else { return }
    running = true
    clock = Timer.scheduledTimer(withTimeInterval: 0.01, repeats: true) { [self] _ in MainActor.assumeIsolated { step() } }
  }
  /// Zum Nicken braucht es mehr Werte als für die Haltung
  private func step() { if self === Script.nod { for _ in 0..<4 { beat(0.025) } } else { beat(0.1) } }
  private func beat(_ dt: Double) {
    t += dt
    guard var a = angle else { last = nil; return }
    sent += dt
    var yaw = 0.0
    if let m = move {
      let u = (t - m.at) / 0.55
      if m.kind == "n", u > 0, u < Double(m.n) { a += 16 * (1 - cos(2 * .pi * u)) / 2 }
      if m.kind == "s", u > 0, u < 1.5 { yaw = 20 * sin(2 * .pi * u) }
      if u > 4 { move = nil }
    }
    let k = Double.pi / 180, r = a * k, s = side * k, spin = last.map { Vec(x: -(a - $0.a) * k / dt, z: (yaw - $0.yaw) * k / dt) } ?? Vec()
    last = (a, yaw)
    onSample?(HeadSample(t: t, gravity: Vec(x: sin(s), y: cos(s) * sin(r), z: -cos(s) * cos(r)), yaw: yaw * k, spin: self === Script.nod ? spin : Vec()))
  }
  func stop() { running = false; clock?.invalidate(); clock = nil; last = nil }
}
