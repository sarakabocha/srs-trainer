import AVFoundation
import Observation

/// Reads Korean aloud.
@MainActor @Observable
final class Reader: NSObject, AVSpeechSynthesizerDelegate {
    private(set) var isReading = false
    @ObservationIgnored private let voice = AVSpeechSynthesizer()
    @ObservationIgnored private var last: ObjectIdentifier?

    override init() {
        super.init()
        voice.delegate = self
    }

    /// Each speaker gets a pitch of their own.
    func read(_ lines: [(speaker: String, text: String)]) {
        stop()
        // Heard even with the ringer off, since it only plays when asked to
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .spokenAudio, options: .duckOthers)
        try? AVAudioSession.sharedInstance().setActive(true)
        let pitches: [Float] = [1, 1.2, 0.85, 1.1]
        var speakers: [String] = []
        for line in lines {
            if !speakers.contains(line.speaker) { speakers.append(line.speaker) }
            let words = AVSpeechUtterance(string: line.text)
            words.voice = AVSpeechSynthesisVoice(language: "ko-KR")
            words.rate = AVSpeechUtteranceDefaultSpeechRate * 0.9
            words.pitchMultiplier = pitches[speakers.firstIndex(of: line.speaker)! % pitches.count]
            words.postUtteranceDelay = 0.25
            last = ObjectIdentifier(words)
            isReading = true
            voice.speak(words)
        }
    }

    func stop() {
        last = nil
        guard isReading else { return }
        isReading = false
        voice.stopSpeaking(at: .immediate)
        rest()
    }

    private func rest() { try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation) }

    // Called on the system's own threads
    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        let id = ObjectIdentifier(utterance)
        Task { @MainActor in
            guard id == last else { return }
            last = nil
            isReading = false
            rest()
        }
    }
}
