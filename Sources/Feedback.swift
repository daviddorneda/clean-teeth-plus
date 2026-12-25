import AVFoundation
import UIKit

/// Sonido y vibración. La sesión de audio es `.playback` con `mixWithOthers`:
/// suena aunque el iPhone esté en silencio (manda el botón del altavoz de la app).
/// Mientras suena un aviso se añade `duckOthers`: tu música baja de volumen y luego vuelve sola.
@MainActor
final class Feedback {
    static let shared = Feedback()

    private var nextPlayer: AVAudioPlayer?
    private var donePlayer: AVAudioPlayer?
    private var restoreTask: Task<Void, Never>?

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
        guard let player else { return }
        // Baja la música mientras suena el aviso (y reactiva la sesión por si una llamada la interrumpió).
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .default, options: AudioConfig.duckOptions)
        try? session.setActive(true)
        player.volume = 1
        player.currentTime = 0
        player.play()

        // Al acabar el aviso se quita el "duck" y la música recupera el volumen.
        restoreTask?.cancel()
        let wait = UInt64((player.duration + 0.35) * 1_000_000_000)
        restoreTask = Task {
            try? await Task.sleep(nanoseconds: wait)
            guard !Task.isCancelled else { return }
            Self.activateSession()
        }
    }
}

/// Opciones de la sesión de audio: mezclar con tu música y, durante un aviso, bajarle el volumen.
enum AudioConfig {
    static let options: AVAudioSession.CategoryOptions = [.mixWithOthers]
    static let duckOptions: AVAudioSession.CategoryOptions = [.mixWithOthers, .duckOthers]
}
