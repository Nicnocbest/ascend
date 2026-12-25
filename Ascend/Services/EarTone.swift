import AVFoundation
import AudioToolbox

/// Töne und Stimme im Ohr. Eine unhörbar leise Spur hält Ascend am Laufen, auch wenn das iPhone gesperrt ist. Deine Musik läuft daneben weiter.
@MainActor
final class EarTone {
    private(set) var on = false
    /// Was mit dem Ton passiert, fürs Protokoll
    var note: (String) -> Void = { _ in }
    /// Kopfhörer rein, raus oder gewechselt
    var moved: () -> Void = {}
    private var silence: AVAudioPlayer?
    private var sound: AVAudioPlayer?
    private let voice = AVSpeechSynthesizer()
    private var failing = false

    /// Nicht ganz still, sondern an der untersten Grenze. Reine Nullen könnte iOS für „spielt nichts“ halten und Ascend schlafen legen.
    private static let hum = Beep.wave(2) { t in sin(2 * .pi * 40 * t) * 0.00004 }

    init() {
        let c = NotificationCenter.default
        // Nach einem Anruf geht es von allein weiter
        c.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] n in
            let over = n.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt == AVAudioSession.InterruptionType.ended.rawValue
            MainActor.assumeIsolated { self?.broken(over) }
        }
        c.addObserver(forName: AVAudioSession.routeChangeNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.moved() }
        }
        // Selten startet iOS seine Tontechnik neu, dann sind alle Spuren tot
        c.addObserver(forName: AVAudioSession.mediaServicesWereResetNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.silence = nil
                self?.sound = nil
                if self?.on == true { self?.start() }
            }
        }
    }

    private func broken(_ over: Bool) {
        guard on else { return }
        note(over ? "Unterbrechung vorbei" : "Ton unterbrochen")
        if over { start() }
    }

    /// Läuft die leise Spur gerade wirklich?
    var runs: Bool { silence?.isPlaying == true }

    func start() {
        on = true
        guard Demo.hears else { return }
        // Läuft sie schon, nichts anfassen: Im Hintergrund kann jeder Griff an die Tonsitzung schiefgehen
        guard !runs else { return }
        let error = wake()
        if silence == nil {
            silence = try? AVAudioPlayer(data: Self.hum)
            silence?.numberOfLoops = -1
        }
        let ok = silence?.play() == true
        if ok == failing {
            failing = !ok
            note(ok ? "Ton läuft wieder" : "Ton startet nicht\(error.map { ", Fehler \($0)" } ?? "")")
        }
    }

    /// nil heißt: alles gut, sonst die Nummer von iOS
    @discardableResult
    private func wake() -> Int? {
        let s = AVAudioSession.sharedInstance()
        do {
            try s.setCategory(.playback, options: [.mixWithOthers])
            try s.setActive(true)
            return nil
        } catch {
            return (error as NSError).code
        }
    }

    /// Ein Anruf, andere Kopfhörer oder die Kamera halten die Spur manchmal an. Dann neu starten, sonst legt iOS die App schlafen.
    func check() {
        if on, Demo.hears, !runs { start() }
    }

    func stop() {
        on = false
        failing = false
        hush()
        guard Demo.hears else { return }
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
    var inEar: Bool {
        AVAudioSession.sharedInstance().currentRoute.outputs.contains { [.bluetoothA2DP, .bluetoothHFP, .bluetoothLE, .headphones, .usbAudio].contains($0.portType) }
    }

    /// notes: wann und wie hoch. Jeder Ton klingt weich aus.
    private func play(_ notes: [(at: Double, hz: Double)], _ loud: Double, aloud: Bool = false) {
        guard Demo.hears, aloud || inEar else { return }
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
