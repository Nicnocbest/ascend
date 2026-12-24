import AVFoundation
import AudioToolbox

/// Töne und Stimme im Ohr. Eine lautlose Spur hält Ascend am Laufen, auch wenn das iPhone gesperrt ist. Deine Musik läuft daneben weiter.
@MainActor
final class EarTone {
    private(set) var on = false
    private var silence: AVAudioPlayer?
    private var sound: AVAudioPlayer?
    private let voice = AVSpeechSynthesizer()

    init() {
        // Nach einem Anruf geht es von allein weiter
        NotificationCenter.default.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] n in
            let over = n.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt == AVAudioSession.InterruptionType.ended.rawValue
            MainActor.assumeIsolated { if over, self?.on == true { self?.start() } }
        }
    }

    func start() {
        on = true
        guard !Demo.isOn else { return }
        wake()
        if silence == nil {
            silence = try? AVAudioPlayer(data: Beep.wave(2) { _ in 0 })
            silence?.numberOfLoops = -1
        }
        silence?.play()
    }

    private func wake() {
        let s = AVAudioSession.sharedInstance()
        try? s.setCategory(.playback, options: [.mixWithOthers])
        try? s.setActive(true)
    }

    /// Ein Anruf, andere Kopfhörer oder die Kamera halten die Spur manchmal an. Dann neu starten, sonst legt iOS die App schlafen.
    func check() {
        if on, !Demo.isOn, silence?.isPlaying != true { start() }
    }

    func stop() {
        on = false
        hush()
        guard !Demo.isOn else { return }
        silence?.stop()
        sound?.stop()
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    // MARK: Klänge

    func warn() { play([(0, 587.33), (0.2, 440)], 0.7) }
    func good() { play([(0, 587.33), (0.13, 880)], 0.4) }
    func done() { play([(0, 880)], 0.4) }
    func buzz() { AudioServicesPlaySystemSound(kSystemSoundID_Vibrate) }

    /// Aus den Einstellungen, auch wenn gerade nichts gemessen wird. Den hast du selbst angetippt, der darf auch aus dem iPhone kommen.
    func sample() {
        if !on { wake() }
        play([(0, 587.33), (0.2, 440)], 0.7, aloud: true)
    }

    /// Stecken Kopfhörer drin? Ohne sie käme ein Ton aus dem iPhone, auch wenn es stumm ist, zum Beispiel mitten im Unterricht.
    private var inEar: Bool {
        AVAudioSession.sharedInstance().currentRoute.outputs.contains { [.bluetoothA2DP, .bluetoothHFP, .bluetoothLE, .headphones, .usbAudio].contains($0.portType) }
    }

    /// notes: wann und wie hoch. Jeder Ton klingt weich aus.
    private func play(_ notes: [(at: Double, hz: Double)], _ loud: Double, aloud: Bool = false) {
        guard !Demo.isOn, aloud || inEar else { return }
        sound = try? AVAudioPlayer(data: Beep.wave(1.3) { t in
            notes.reduce(0) { sum, n in
                let u = t - n.at
                guard u > 0 else { return sum }
                let shape = min(1, u / 0.012) * exp(-u * 5)
                return sum + loud * 0.6 * shape * (sin(2 * .pi * n.hz * u) + 0.25 * sin(4 * .pi * n.hz * u) * exp(-u * 6))
            }
        })
        sound?.play()
    }

    // MARK: Stimme

    func say(_ text: String) {
        guard !Demo.isOn else { return }
        let u = AVSpeechUtterance(string: text)
        u.voice = AVSpeechSynthesisVoice(language: "de-DE")
        u.rate = 0.48
        voice.speak(u)
    }

    func hush() { voice.stopSpeaking(at: .immediate) }
}
