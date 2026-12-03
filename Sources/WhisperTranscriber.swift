// Older-Mac build only (scripts/build.sh adds -D LEGACY on Intel Macs and on macOS before 27).
// Same class name and methods as LiveTranscriber.swift, so the rest of the app doesn't change.
#if LEGACY
import AVFoundation
import CryptoKit
import whisper

enum TranscribeError: LocalizedError {
    case notRunning
    case noInput
    case modelDownload(String)
    case modelLoad
    case whisperFailed(Int32)
    var errorDescription: String? {
        switch self {
        case .notRunning: return "Recording wasn't running."
        case .noInput: return "No microphone input was found."
        case .modelDownload(let why): return "Couldn't download the speech model (\(why))."
        case .modelLoad: return "Couldn't load the speech model."
        case .whisperFailed(let code): return "The speech engine failed (code \(code))."
        }
    }
}

/// Records from the default microphone, then transcribes on this Mac with Whisper (whisper.cpp,
/// the same engine and model as the Windows and Android apps) when you stop.
/// Audio is also written to a WAV file for retry. No time limit, but a long dictation takes
/// longer to transcribe after you let go, because the text isn't produced while you talk.
final class LiveTranscriber {
    static let locale = Locale(identifier: "en-US")

    /// Called on the main thread with a 0...1 input level.
    var onLevel: ((Float) -> Void)?
    /// Not used by this engine (the whole transcript arrives at once). Kept so the app code is the same.
    var onSegment: (@MainActor (String) -> Void)?

    private let engine = AVAudioEngine()
    private let lock = NSLock()
    // Guarded by `lock` (touched from the audio thread).
    private var converter: AVAudioConverter?
    private var samples: [Float] = []
    private var file: AVAudioFile?
    private var accepting = false

    private var running = false
    private var recordingURL = Paths.currentRecording
    private var words: [String] = []
    private var configObserver: NSObjectProtocol?
    private var lastLevelPost = 0.0
    /// Loudest moment of the recording (dBFS). Whisper invents words like "Thank you" on silence,
    /// so a recording that never got loud is treated as no speech.
    private var peakDb: Float = -160
    static let speechThresholdDb: Float = -50

    /// What Whisper wants: 16 kHz, one channel, 32-bit float.
    static let whisperFormat = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: 16_000,
                                             channels: 1, interleaved: false)!

    // MARK: Model

    static let modelName = "ggml-base.en.bin"
    static let modelURL = URL(string: "https://huggingface.co/ggerganov/whisper.cpp/resolve/main/ggml-base.en.bin")!
    static let modelSHA256 = "a03779c86df3323075f5e796cb2ce5029f00ec8869eee3fdfb897afe36c6d002"
    static let modelBytes: Int64 = 147_964_211
    static var modelPath: URL {
        let dir = Paths.support.appendingPathComponent("Models", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent(modelName)
    }

    private static let prepareLock = NSLock()
    private static var prepareTask: Task<Void, Error>?

    /// Download the speech model if needed (about 150 MB, once) and load it. Safe to call repeatedly.
    static func prepareModel() async throws {
        let task: Task<Void, Error> = prepareLock.withLock {
            if let prepareTask { return prepareTask }
            let t = Task<Void, Error> {
                try await downloadModelIfNeeded()
                try WhisperEngine.load(modelPath.path)
            }
            prepareTask = t
            return t
        }
        do {
            try await task.value
        } catch {
            prepareLock.withLock { prepareTask = nil }   // let the next call try again
            throw error
        }
    }

    private static func downloadModelIfNeeded() async throws {
        let fm = FileManager.default
        let size = (try? fm.attributesOfItem(atPath: modelPath.path)[.size] as? NSNumber)?.int64Value
        if size == modelBytes { return }
        try? fm.removeItem(at: modelPath)
        Log.write("downloading speech model")
        let temp: URL
        do {
            (temp, _) = try await URLSession.shared.download(from: modelURL)
        } catch {
            throw TranscribeError.modelDownload(error.localizedDescription)
        }
        defer { try? fm.removeItem(at: temp) }
        guard try sha256(of: temp) == modelSHA256 else {
            throw TranscribeError.modelDownload("the file didn't match its checksum")
        }
        try fm.moveItem(at: temp, to: modelPath)
        Log.write("speech model ready")
    }

    private static func sha256(of url: URL) throws -> String {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        var hasher = SHA256()
        while true {
            let chunk = handle.readData(ofLength: 1 << 20)
            if chunk.isEmpty { break }
            hasher.update(data: chunk)
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }

    // MARK: Live

    /// Starts the microphone immediately (so no words are lost) and warms up the model in the background.
    func start(recordingTo url: URL, words: [String]) throws {
        try? FileManager.default.removeItem(at: url)
        recordingURL = url
        self.words = words
        lock.lock(); accepting = true; samples = []; converter = nil; file = nil; lock.unlock()
        peakDb = -160

        try installTapAndStart()
        observeConfigChanges()
        running = true
        Task.detached(priority: .userInitiated) { try? await Self.prepareModel() }
    }

    /// Stops recording and returns the full transcript.
    func stop() async throws -> String {
        teardownAudio()
        guard running else { throw TranscribeError.notRunning }
        running = false
        let audio: [Float] = lock.withLock {
            accepting = false
            file = nil              // closes the WAV
            let taken = samples
            samples = []
            return taken
        }
        Log.write(String(format: "recording peak %.0f dBFS", peakDb))
        if peakDb < Self.speechThresholdDb { return "" }
        return try await Self.transcribe(audio, words: words)
    }

    /// Stops without transcribing. The audio captured so far stays on disk.
    func cancel() {
        teardownAudio()
        running = false
        lock.lock()
        accepting = false
        file = nil
        samples = []
        lock.unlock()
    }

    // MARK: Audio

    private func installTapAndStart() throws {
        let input = engine.inputNode
        let format = input.outputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0 else { throw TranscribeError.noInput }
        input.removeTap(onBus: 0)
        input.installTap(onBus: 0, bufferSize: 4096, format: format) { [weak self] buffer, _ in
            self?.receive(buffer)
        }
        engine.prepare()
        try engine.start()
    }

    private func teardownAudio() {
        if let configObserver { NotificationCenter.default.removeObserver(configObserver) }
        configObserver = nil
        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
    }

    /// Mic switched (AirPods connected, etc.): reinstall the tap on the new format.
    private func observeConfigChanges() {
        configObserver = NotificationCenter.default.addObserver(
            forName: .AVAudioEngineConfigurationChange, object: engine, queue: .main
        ) { [weak self] _ in
            guard let self else { return }
            self.lock.lock(); let live = self.accepting; self.lock.unlock()
            guard live else { return }
            let watchdog = MicWatchdog.arm("switch")
            try? self.installTapAndStart()
            MicWatchdog.disarm(watchdog)
        }
    }

    private func receive(_ buffer: AVAudioPCMBuffer) {
        postLevel(buffer)
        lock.lock()
        defer { lock.unlock() }
        guard accepting else { return }
        if converter == nil || converter?.inputFormat != buffer.format {
            converter = AVAudioConverter(from: buffer.format, to: Self.whisperFormat)
        }
        guard let converter, let pcm = Self.convert(buffer, with: converter, final: false) else { return }
        Self.append(pcm, to: &samples)
        if file == nil {
            file = try? AVAudioFile(forWriting: recordingURL, settings: pcm.format.settings,
                                    commonFormat: pcm.format.commonFormat, interleaved: pcm.format.isInterleaved)
        }
        try? file?.write(from: pcm)
    }

    /// Converts one buffer to Whisper's format. `final` flushes what the converter still holds.
    private static func convert(_ buffer: AVAudioPCMBuffer?, with converter: AVAudioConverter, final: Bool) -> AVAudioPCMBuffer? {
        let inputFrames = Double(buffer?.frameLength ?? 0)
        let ratio = whisperFormat.sampleRate / converter.inputFormat.sampleRate
        let capacity = AVAudioFrameCount(inputFrames * ratio) + 4096
        guard let out = AVAudioPCMBuffer(pcmFormat: whisperFormat, frameCapacity: capacity) else { return nil }
        var fed = false
        var failure: NSError?
        let status = converter.convert(to: out, error: &failure) { _, outStatus in
            if !fed, let buffer {
                fed = true
                outStatus.pointee = .haveData
                return buffer
            }
            outStatus.pointee = final ? .endOfStream : .noDataNow
            return nil
        }
        guard status != .error, out.frameLength > 0 else { return nil }
        return out
    }

    private static func append(_ pcm: AVAudioPCMBuffer, to samples: inout [Float]) {
        guard let data = pcm.floatChannelData?[0] else { return }
        samples.append(contentsOf: UnsafeBufferPointer(start: data, count: Int(pcm.frameLength)))
    }

    static func rmsDb(_ buffer: AVAudioPCMBuffer) -> Float? {
        guard let data = buffer.floatChannelData?[0], buffer.frameLength > 0 else { return nil }
        var sum: Float = 0
        let n = Int(buffer.frameLength)
        for i in 0..<n { sum += data[i] * data[i] }
        return 20 * log10(max((sum / Float(n)).squareRoot(), 0.000_01))
    }

    private func postLevel(_ buffer: AVAudioPCMBuffer) {
        guard let db = Self.rmsDb(buffer) else { return }
        peakDb = max(peakDb, db)
        let now = ProcessInfo.processInfo.systemUptime
        guard now - lastLevelPost > 0.05 else { return }
        lastLevelPost = now
        let level = max(0, min(1, (db + 55) / 45))
        DispatchQueue.main.async { [weak self] in self?.onLevel?(level) }
    }

    // MARK: Transcribing

    static func normalize(_ text: String) -> String {
        text.replacingOccurrences(of: "[ \\t]+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Whisper marks non-speech as "[BLANK_AUDIO]", "(silence)", "[Music]". Those are never dictation.
    static func stripNonSpeech(_ text: String) -> String {
        var out = text.replacingOccurrences(of: "\\[[^\\]]*\\]", with: " ", options: .regularExpression)
        out = out.replacingOccurrences(of: "\\((?i:silence|music|blank audio|inaudible|applause|laughter|noise)[^)]*\\)",
                                       with: " ", options: .regularExpression)
        return normalize(out)
    }

    private static func transcribe(_ samples: [Float], words: [String]) async throws -> String {
        try await prepareModel()
        // The custom words go in as a hint, so Whisper is more likely to spell them the user's way.
        let hint = words.isEmpty ? "" : "Names and terms: " + words.prefix(60).joined(separator: ", ") + "."
        return try await withCheckedThrowingContinuation { cont in
            WhisperEngine.queue.async {
                do { cont.resume(returning: stripNonSpeech(try WhisperEngine.run(samples, hint: hint))) }
                catch { cont.resume(throwing: error) }
            }
        }
    }

    /// Transcribe a saved audio file (used for "Retry last recording" and self-tests).
    static func transcribeFile(_ url: URL, words: [String]) async throws -> String {
        let audio = try AVAudioFile(forReading: url)
        guard let converter = AVAudioConverter(from: audio.processingFormat, to: whisperFormat) else {
            throw TranscribeError.noInput
        }
        var samples: [Float] = []
        var peak: Float = -160
        let chunk: AVAudioFrameCount = 16_384
        while audio.framePosition < audio.length {
            guard let buffer = AVAudioPCMBuffer(pcmFormat: audio.processingFormat, frameCapacity: chunk) else { break }
            try audio.read(into: buffer, frameCount: chunk)
            if buffer.frameLength == 0 { break }
            peak = max(peak, rmsDb(buffer) ?? -160)
            if let pcm = convert(buffer, with: converter, final: false) { append(pcm, to: &samples) }
        }
        if let pcm = convert(nil, with: converter, final: true) { append(pcm, to: &samples) }
        if peak < speechThresholdDb { return "" }
        return try await transcribe(samples, words: words)
    }
}

/// The loaded Whisper model. Everything here runs on `queue`, one job at a time.
private enum WhisperEngine {
    static let queue = DispatchQueue(label: "tv.mikehobbs.prosperityvoice.whisper", qos: .userInitiated)
    private static var context: OpaquePointer?
    private static var loadedPath: String?
    private static var exitHookInstalled = false

    /// Called at exit (never from `queue`). Waits for a running transcription to finish first.
    static func unload() {
        queue.sync {
            if let context { whisper_free(context) }
            context = nil
            loadedPath = nil
        }
    }

    static func load(_ path: String) throws {
        try queue.sync {
            if context != nil, loadedPath == path { return }
            whisper_log_set({ _, _, _ in }, nil)   // keep whisper.cpp's own messages out of the terminal
            var params = whisper_context_default_params()
            #if arch(x86_64)
            params.use_gpu = false   // Metal on Intel graphics is unreliable in whisper.cpp; the CPU path is safe
            #endif
            guard let ctx = whisper_init_from_file_with_params(path, params) else { throw TranscribeError.modelLoad }
            context = ctx
            loadedPath = path
            // Free the model before the process exits. whisper.cpp's Metal code aborts in its own
            // exit cleanup if a model is still loaded, which would look like a crash on every quit.
            // Registered after the model loads, so it runs before that cleanup.
            if !exitHookInstalled {
                exitHookInstalled = true
                atexit { WhisperEngine.unload() }
            }
        }
    }

    /// Caller is on `queue`.
    static func run(_ samples: [Float], hint: String) throws -> String {
        guard let context else { throw TranscribeError.modelLoad }
        // Whisper needs at least a second of audio; pad short clips with silence.
        var audio = samples
        let minimum = 16_000 + 1_600
        if audio.count < minimum { audio.append(contentsOf: [Float](repeating: 0, count: minimum - audio.count)) }

        var params = whisper_full_default_params(WHISPER_SAMPLING_GREEDY)
        params.n_threads = Int32(max(1, min(8, ProcessInfo.processInfo.activeProcessorCount - 1)))
        params.translate = false
        params.no_context = true
        params.print_special = false
        params.print_progress = false
        params.print_realtime = false
        params.print_timestamps = false
        params.suppress_blank = true
        params.suppress_nst = true

        let status: Int32 = "en".withCString { language in
            hint.withCString { prompt in
                params.language = language
                params.initial_prompt = hint.isEmpty ? nil : prompt
                return audio.withUnsafeBufferPointer { whisper_full(context, params, $0.baseAddress, Int32($0.count)) }
            }
        }
        guard status == 0 else { throw TranscribeError.whisperFailed(status) }
        var text = ""
        for i in 0..<whisper_full_n_segments(context) {
            if let piece = whisper_full_get_segment_text(context, i) { text += String(cString: piece) }
        }
        return text
    }
}
#endif
