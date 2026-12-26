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
    private let speaker = Speaker()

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

    /// Dice un texto con la voz de iOS (la música baja mientras habla).
    func speak(_ text: String) { speaker.speak(text) }

    func stopSpeaking() { speaker.stop() }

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
            if !Feedback.shared.speaker.busy { Self.activateSession() }
        }
    }
}

/// Opciones de la sesión de audio: mezclar con tu música y, durante un aviso, bajarle el volumen.
enum AudioConfig {
    static let options: AVAudioSession.CategoryOptions = [.mixWithOthers]
    static let duckOptions: AVAudioSession.CategoryOptions = [.mixWithOthers, .duckOthers]
}

/// Voz de iOS. Baja la música mientras habla y la devuelve al terminar.
final class Speaker: NSObject, AVSpeechSynthesizerDelegate {
    private let synth = AVSpeechSynthesizer()
    private(set) var busy = false

    override init() {
        super.init()
        synth.delegate = self
    }

    func speak(_ text: String) {
        guard !text.isEmpty else { return }
        synth.stopSpeaking(at: .immediate)
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .default, options: AudioConfig.duckOptions)
        try? session.setActive(true)
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = AVSpeechSynthesisVoice(language: Locale.preferredLanguages.first ?? "es-ES")
        utterance.preUtteranceDelay = 0.45
        utterance.volume = 1
        busy = true
        synth.speak(utterance)
    }

    func stop() {
        synth.stopSpeaking(at: .immediate)
    }

    private func finish() {
        busy = false
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .default, options: AudioConfig.options)
    }

    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) { finish() }
    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) { finish() }
}
