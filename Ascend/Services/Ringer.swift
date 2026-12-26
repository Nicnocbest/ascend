import AVFoundation
import AudioToolbox

/// Klingelt in Ascend weiter, wenn der Wecker von iOS schon aus ist, die Aufgabe aber noch nicht geschafft. Fängt leise an und wird lauter.
@MainActor
final class Ringer {
    static let shared = Ringer()
    private var player: AVAudioPlayer?
    private var buzz: Task<Void, Never>?
    private(set) var on = false

    /// Drei helle Schläge, dann eine Pause
    private static let sound = Beep.wave(2) { t in
        [(0.0, 987.77), (0.18, 1318.51), (0.36, 1567.98), (0.9, 987.77), (1.08, 1318.51), (1.26, 1567.98)].reduce(0) { sum, n in
            let u = t - n.0
            guard u > 0 else { return sum }
            return sum + 0.5 * min(1, u / 0.006) * exp(-u * 9) * (sin(2 * .pi * n.1 * u) + 0.3 * sin(4 * .pi * n.1 * u) * exp(-u * 8))
        }
    }

    func start() {
        guard !on else { return }
        on = true
        guard Demo.hears else { return }
        let s = AVAudioSession.sharedInstance()
        try? s.setCategory(.playback, options: [.mixWithOthers])
        try? s.setActive(true)
        if player == nil {
            player = try? AVAudioPlayer(data: Self.sound)
            player?.numberOfLoops = -1
        }
        player?.currentTime = 0
        player?.volume = 0.25
        player?.play()
        player?.setVolume(1, fadeDuration: 14)
        buzz = Task {
            while !Task.isCancelled {
                AudioServicesPlaySystemSound(kSystemSoundID_Vibrate)
                try? await Task.sleep(for: .seconds(2))
            }
        }
    }

    func stop() {
        guard on else { return }
        on = false
        buzz?.cancel()
        player?.stop()
    }
}
