import Foundation
struct FakeImage { var cgImage: Int? { nil } }
enum PhotoVault { static func delete(_ f: String) {}; static func image(_ f: String) -> FakeImage? { nil }; static func save(_ i: Int) throws -> String { "" } }
enum Img { static func flip(_ i: Int) -> Int? { nil } }
enum Install { static let ends: Date? = nil }
@MainActor final class Background { static let shared = Background(); func later() {} }
@MainActor final class HealthService { static let shared = HealthService(); func moves(since: Date, _ now: Date) async -> [Date] { [] } }
enum BustStage { enum Look { case idle, good, bent, warned } }
enum Demo { static let isOn = false; static let hears = true; static var today: Day? { nil }; static var now: Date { Date() }; static func value(_ k: String) -> String? { nil }; static func data(today: Day) -> AppData { AppData(startDay: today) }
  @MainActor static var head: HeadSensor? { Script.shared } }

/// Kopf nach Drehbuch. Zehnmal so schnell wie echt.
@MainActor final class Script: HeadSensor {
  static let shared = Script()
  var onSample: ((HeadSample) -> Void)?
  var onLink: ((Bool) -> Void)?
  var denied = false
  /// nil: Die AirPods sind draußen
  var angle: Double? = 0
  /// Zur Schulter
  var side = 0.0
  private(set) var running = false
  /// So viel Zeit wurde gemeldet, seit start
  var sent = 0.0, t = 0.0
  private var clock: Timer?
  func start() {
    guard clock == nil else { return }
    running = true
    clock = Timer.scheduledTimer(withTimeInterval: 0.01, repeats: true) { _ in MainActor.assumeIsolated { Script.shared.beat() } }
  }
  private func beat() { t += 0.1; guard let a = angle else { return }; sent += 0.1; let r = a * .pi / 180, s = side * .pi / 180; onSample?(HeadSample(t: t, gravity: Vec(x: sin(s), y: cos(s) * sin(r), z: -cos(s) * cos(r)), yaw: 0)) }
  func stop() { running = false; clock?.invalidate(); clock = nil }
}
