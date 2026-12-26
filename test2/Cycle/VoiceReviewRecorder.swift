import AVFoundation
import Speech
import SwiftUI

@MainActor
final class VoiceReviewRecorder: NSObject, ObservableObject, AVAudioRecorderDelegate, AVAudioPlayerDelegate {
    @Published var preparing = false
    @Published var recording = false
    @Published var transcribing = false
    @Published var playing = false
    @Published var message: String?
    private var recorder: AVAudioRecorder?
    private var player: AVAudioPlayer?
    private var task: SFSpeechRecognitionTask?
    private var recognitionTimeout: Task<Void, Never>?
    private var onText: ((String) -> Void)?
    private var audioURL: URL?
    private var closing = false
    private var recognizer: SFSpeechRecognizer?

    func start(url: URL, didStart: @escaping () -> Bool, onText: @escaping (String) -> Void) async {
        guard !recording, !preparing, !transcribing else { return }
        closing = false
        preparing = true
        defer { preparing = false }
        let allowed = await AVAudioApplication.requestRecordPermission()
        guard !closing, !Task.isCancelled else { return }
        guard allowed else { message = "Разрешите микрофон в настройках iPhone. Итог можно записать текстом."; return }
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker, .allowBluetooth])
            try session.setActive(true)
            let recorder = try AVAudioRecorder(url: url, settings: [
                AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: 44100,
                AVNumberOfChannelsKey: 1, AVEncoderAudioQualityKey: AVAudioQuality.high.rawValue
            ])
            recorder.delegate = self
            guard recorder.record(forDuration: 300) else { throw CycleError.unavailable }
            self.recorder = recorder
            self.audioURL = url
            self.onText = onText
            recording = true
            message = "Идёт запись · до 5 минут"
            if !didStart() {
                self.onText = nil
                self.audioURL = nil
                stop()
                message = "Не удалось прикрепить запись. Проверь свободное место."
            }
        } catch { message = error.localizedDescription }
    }
    func stop() {
        guard recording else { return }
        transcribing = true
        recorder?.stop()
        recording = false
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }
    nonisolated func audioRecorderDidFinishRecording(_ recorder: AVAudioRecorder, successfully flag: Bool) {
        Task { @MainActor in
            self.recording = false
            self.transcribing = true
            try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
            if flag, let url = self.audioURL { await self.recognize(url) }
            else { self.finishRecognition(); self.message = "Запись прервалась. Проверьте сохранённое аудио." }
        }
    }
    func retry(url: URL, onText: @escaping (String) -> Void) async {
        guard !recording, !transcribing, !preparing else { return }
        self.onText = onText
        transcribing = true
        await recognize(url)
    }
    private func recognize(_ url: URL) async {
        message = "Аудио сохранено. Готовлю текст…"
        let allowed = await withCheckedContinuation { continuation in
            SFSpeechRecognizer.requestAuthorization { continuation.resume(returning: $0 == .authorized) }
        }
        guard allowed, let recognizer = SFSpeechRecognizer(locale: Locale(identifier: "ru-RU")),
              recognizer.isAvailable, recognizer.supportsOnDeviceRecognition else {
            finishRecognition()
            message = "Аудио сохранено. Распознавание на этом iPhone сейчас недоступно; текст можно добавить вручную."
            return
        }
        let request = SFSpeechURLRecognitionRequest(url: url)
        self.recognizer = recognizer
        request.requiresOnDeviceRecognition = true
        request.addsPunctuation = true
        request.contextualStrings = ["C++", "LeetCode", "mutex", "atomic", "deadlock", "thread pool", "Школа 21", "Kwork"]
        request.shouldReportPartialResults = false
        transcribing = true
        task = recognizer.recognitionTask(with: request) { [self] result, error in
            Task { @MainActor in
                guard self.transcribing else { return }
                if let result, result.isFinal {
                    self.onText?(result.bestTranscription.formattedString)
                    self.message = "Текст готов. Его можно поправить."
                    self.finishRecognition()
                } else if error != nil {
                    self.message = "Аудио сохранено. Распознать речь не удалось; можно вписать текст самостоятельно."
                    self.finishRecognition()
                }
            }
        }
        recognitionTimeout = Task { [weak self] in
            try? await Task.sleep(for: .seconds(60))
            guard !Task.isCancelled, let self, self.transcribing else { return }
            self.message = "Аудио сохранено. Распознавание заняло слишком много времени."
            self.finishRecognition()
        }
    }
    private func finishRecognition() {
        transcribing = false
        recognitionTimeout?.cancel()
        task?.cancel()
        task = nil
        recognizer = nil
        onText = nil
    }
    func play(_ url: URL) {
        if playing { player?.stop(); playing = false; return }
        do {
            try AVAudioSession.sharedInstance().setCategory(.playback)
            try AVAudioSession.sharedInstance().setActive(true)
            player = try AVAudioPlayer(contentsOf: url)
            player?.delegate = self
            playing = player?.play() == true
        } catch { message = error.localizedDescription }
    }
    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        Task { @MainActor in self.playing = false }
    }
    func close() {
        closing = true
        stop()
        player?.stop()
        playing = false
    }
}
