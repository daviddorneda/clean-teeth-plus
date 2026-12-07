import AVFoundation
import UIKit

/// Sonido y vibración. La sesión de audio es `.ambient` con `mixWithOthers`:
/// no corta tu música/podcast y respeta el interruptor de silencio
/// (la vibración sigue funcionando aunque el iPhone esté en silencio).
@MainActor
final class Feedback {
    static let shared = Feedback()

    private var nextPlayer: AVAudioPlayer?
    private var donePlayer: AVAudioPlayer?

    private init() {
        try? AVAudioSession.sharedInstance().setCategory(.ambient, mode: .default, options: [.mixWithOthers])
        nextPlayer = Self.makePlayer("next")
        donePlayer = Self.makePlayer("done")
    }

    private static func makePlayer(_ name: String) -> AVAudioPlayer? {
        guard let url = Bundle.main.url(forResource: name, withExtension: "wav") else { return nil }
        let player = try? AVAudioPlayer(contentsOf: url)
        player?.prepareToPlay()
        return player
    }

    func areaChanged(sound: Bool, haptics: Bool) {
        if sound { play(nextPlayer) }
        if haptics { UIImpactFeedbackGenerator(style: .heavy).impactOccurred() }
    }

    func finished(sound: Bool, haptics: Bool) {
        if sound { play(donePlayer) }
        if haptics { UINotificationFeedbackGenerator().notificationOccurred(.success) }
    }

    private func play(_ player: AVAudioPlayer?) {
        player?.currentTime = 0
        player?.play()
    }
}
