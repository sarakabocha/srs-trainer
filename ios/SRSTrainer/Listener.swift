import AVFoundation
import Observation
import Speech

/// Hears a spoken Korean answer.
@Observable
final class Listener {
    private(set) var isListening = false
    private(set) var problem: String?

    private let engine = AVAudioEngine()
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var task: SFSpeechRecognitionTask?
    private var quiet: Task<Void, Never>?
    private var heard: [String] = []
    private var onAnswer: (([String]) -> Void)?

    /// Listens until `isRight` accepts what it hears, or until a pause.
    func start(isRight: @escaping (String) -> Bool, onAnswer: @escaping ([String]) -> Void) async {
        guard !isListening else { return }
        problem = nil
        guard await Self.allowed() else { problem = "Allow the microphone and speech recognition in the Settings app, or type instead."; return }
        guard let recognizer = SFSpeechRecognizer(locale: Locale(identifier: "ko-KR")), recognizer.isAvailable else {
            problem = "Korean speech recognition isn’t available right now. Type instead."
            return
        }
        do {
            let audio = AVAudioSession.sharedInstance()
            try audio.setCategory(.record, mode: .measurement, options: .duckOthers)
            try audio.setActive(true, options: .notifyOthersOnDeactivation)
            let request = SFSpeechAudioBufferRecognitionRequest()
            request.shouldReportPartialResults = true
            let input = engine.inputNode
            let format = input.outputFormat(forBus: 0)
            guard format.sampleRate > 0 else { throw CocoaError(.featureUnsupported) }
            input.removeTap(onBus: 0)
            Self.tap(input, format: format, into: request)
            engine.prepare()
            try engine.start()
            self.request = request
            self.onAnswer = onAnswer
            heard = []
            isListening = true
            waitForQuiet(seconds: 6)
            task = Self.recognize(recognizer, request) { [weak self] results, isDone in
                guard let self, self.isListening else { return }
                if !results.isEmpty {
                    self.heard = results
                    self.waitForQuiet(seconds: 1.3)
                }
                if isDone || results.contains(where: isRight) { self.finish() }
            }
        } catch {
            stop()
            problem = "The microphone couldn’t start. Type instead."
        }
    }

    func stop() {
        quiet?.cancel()
        onAnswer = nil
        isListening = false
        engine.stop()
        engine.inputNode.removeTap(onBus: 0)
        request?.endAudio()
        task?.cancel()
        request = nil
        task = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    private func finish() {
        let answer = onAnswer, results = heard
        stop()
        if results.isEmpty { problem = "Didn’t catch that. Try again, or type it." } else { answer?(results) }
    }

    private func waitForQuiet(seconds: Double) {
        quiet?.cancel()
        quiet = Task { [weak self] in
            try? await Task.sleep(for: .seconds(seconds))
            if !Task.isCancelled { self?.finish() }
        }
    }

    // The system calls these back on its own threads, so they must not belong to the main one

    private nonisolated static func allowed() async -> Bool {
        let speech = await withCheckedContinuation { done in
            SFSpeechRecognizer.requestAuthorization { done.resume(returning: $0 == .authorized) }
        }
        return speech ? await AVAudioApplication.requestRecordPermission() : false
    }

    private nonisolated static func tap(_ input: AVAudioInputNode, format: AVAudioFormat, into request: SFSpeechAudioBufferRecognitionRequest) {
        input.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, _ in request.append(buffer) }
    }

    private nonisolated static func recognize(_ recognizer: SFSpeechRecognizer, _ request: SFSpeechAudioBufferRecognitionRequest,
                                              onResult: @escaping @MainActor @Sendable ([String], Bool) -> Void) -> SFSpeechRecognitionTask {
        recognizer.recognitionTask(with: request) { result, error in
            let texts = result?.transcriptions.map(\.formattedString).filter { !$0.isEmpty } ?? []
            let isDone = error != nil || result?.isFinal == true
            Task { @MainActor in onResult(texts, isDone) }
        }
    }
}
