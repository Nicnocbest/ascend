@_exported import Foundation
/// Ton zum Nachspielen: merkt sich, was läuft
public final class AVAudioSession: @unchecked Sendable {
  public class var interruptionNotification: NSNotification.Name { .init("i") }; public class var routeChangeNotification: NSNotification.Name { .init("route") }; public class var mediaServicesWereResetNotification: NSNotification.Name { .init("reset") }
  public enum InterruptionType: UInt { case began = 1, ended = 0 }
  public struct Category: Equatable, Sendable { public static let playback = Category() }
  public struct CategoryOptions: OptionSet, Sendable { public let rawValue: UInt; public init(rawValue: UInt) { self.rawValue = rawValue }; public static let mixWithOthers = Self(rawValue: 1), duckOthers = Self(rawValue: 2) }
  public struct SetActiveOptions: OptionSet, Sendable { public let rawValue: UInt; public init(rawValue: UInt) { self.rawValue = rawValue }; public static let notifyOthersOnDeactivation = Self(rawValue: 1) }
  private static let one = AVAudioSession()
  public class func sharedInstance() -> AVAudioSession { one }
  public var active = false, options: CategoryOptions = []
  /// Stecken die AirPods drin?
  public var ears = true
  public var currentRoute: AVAudioSessionRouteDescription { AVAudioSessionRouteDescription([ears ? .bluetoothA2DP : .builtInSpeaker]) }
  public func setCategory(_ c: Category, options: CategoryOptions = []) throws { self.options = options }
  public func setActive(_ b: Bool, options: SetActiveOptions = []) throws { active = b; if !b { AVAudioPlayer.all.forEach { $0.value?.isPlaying = false } } }
}
public let AVAudioSessionInterruptionTypeKey = "type"
public final class AVAudioPlayer: @unchecked Sendable {
  struct Weak { weak var value: AVAudioPlayer? }
  nonisolated(unsafe) static var all: [Weak] = []
  nonisolated(unsafe) public static var sounds = 0
  let quiet: Bool
  public init(data: Data) throws { let b = [UInt8](data.dropFirst(44)); quiet = stride(from: 0, to: b.count - 1, by: 2).allSatisfy { abs(Int(Int16(bitPattern: UInt16(b[$0]) | UInt16(b[$0 + 1]) << 8))) <= 2 }; Self.all.append(Weak(value: self)) }
  public var currentTime = 0.0, numberOfLoops = 0
  public fileprivate(set) var isPlaying = false
  @discardableResult public func play() -> Bool { isPlaying = AVAudioSession.sharedInstance().active; if !quiet { Self.sounds += 1 }; return isPlaying }
  public func pause() { isPlaying = false }
  public func stop() { isPlaying = false }
  /// Läuft die lautlose Spur?
  public static var silence: Bool { all.contains { $0.value?.isPlaying == true && $0.value?.quiet == true && $0.value?.numberOfLoops == -1 } }
}
public enum AVSpeechBoundary { case immediate, word }
public enum AVSpeechSynthesisVoiceQuality: Int { case `default` = 1, enhanced, premium }
public final class AVSpeechSynthesisVoice { public init?(language: String?) {}; public var language: String { "de-DE" }; public var quality: AVSpeechSynthesisVoiceQuality { .default }; public class func speechVoices() -> [AVSpeechSynthesisVoice] { [] } }
public final class AVSpeechUtterance { public let text: String; public init(string: String) { text = string }; public var voice: AVSpeechSynthesisVoice?; public var rate: Float = 0.5; public var preUtteranceDelay: TimeInterval = 0 }
public protocol AVSpeechSynthesizerDelegate: NSObjectProtocol { func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didStart utterance: AVSpeechUtterance); func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance); func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) }
/// Spricht einen Satz nach dem anderen, `pace` Sekunden je Zeichen. cut: was mittendrin abgebrochen wurde
public final class AVSpeechSynthesizer: @unchecked Sendable {
  nonisolated(unsafe) public static var said: [String] = [], ducks: [Bool] = [], cut: [String] = [], pace = 0.0
  public init() {}
  public weak var delegate: (any AVSpeechSynthesizerDelegate)?
  public var usesApplicationAudioSession = true
  private var line: [AVSpeechUtterance] = [], mouth: Timer?
  public var isSpeaking: Bool { !line.isEmpty }
  @discardableResult public func stopSpeaking(at: AVSpeechBoundary) -> Bool { let gone = line; line = []; mouth?.invalidate(); Self.cut += gone.map(\.text); gone.forEach { delegate?.speechSynthesizer(self, didCancel: $0) }; return !gone.isEmpty }
  public func speak(_ u: AVSpeechUtterance) { Self.said.append(u.text); Self.ducks.append(!usesApplicationAudioSession); line.append(u); if line.count == 1 { next() } }
  private func next() {
    guard let u = line.first else { return }
    delegate?.speechSynthesizer(self, didStart: u)
    mouth = Timer.scheduledTimer(withTimeInterval: u.preUtteranceDelay * (Self.pace > 0 ? 1 : 0) + Double(u.text.count) * Self.pace, repeats: false) { [self] _ in line.removeFirst(); delegate?.speechSynthesizer(self, didFinish: u); next() }
  }
}

public final class AVAudioSessionPortDescription { public let portType: AVAudioSession.Port; public init(_ p: AVAudioSession.Port) { portType = p } }
public final class AVAudioSessionRouteDescription { public let outputs: [AVAudioSessionPortDescription]; public init(_ o: [AVAudioSession.Port]) { outputs = o.map(AVAudioSessionPortDescription.init) } }
extension AVAudioSession { public struct Port: Hashable, RawRepresentable, Sendable { public let rawValue: String; public init(rawValue: String) { self.rawValue = rawValue }; public static let bluetoothA2DP = Port(rawValue: "a2dp"), bluetoothHFP = Port(rawValue: "hfp"), bluetoothLE = Port(rawValue: "le"), headphones = Port(rawValue: "phones"), usbAudio = Port(rawValue: "usb"), builtInSpeaker = Port(rawValue: "speaker") } }
