import AVFoundation
import UIKit

/// Sonido y vibración. La sesión de audio es `.playback` con `mixWithOthers`:
/// suena aunque el iPhone esté en silencio (manda el botón del altavoz de la app)
/// y no corta tu música/podcast.
@MainActor
final class Feedback {
    static let shared = Feedback()

    private var nextPlayer: AVAudioPlayer?
    private var donePlayer: AVAudioPlayer?

    private init() {
        Self.activateSession()
        nextPlayer = Self.makePlayer("next")
        donePlayer = Self.makePlayer("done")
    }

    private static func activateSession() {
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .default, options: AudioConfig.options)
        try? session.setActive(true)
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
        // Se reactiva por si una llamada u otra app interrumpió la sesión.
        Self.activateSession()
        player?.volume = 1
        player?.currentTime = 0
        player?.play()
    }
}

/// Opciones comunes de la sesión de audio. Sin `mixWithOthers` la imagen en imagen es más fiable,
/// pero tu música se pausa mientras la app suena.
enum AudioConfig {
    static let options: AVAudioSession.CategoryOptions = []
}
