import AVFoundation
import CoreMedia
import Darwin
import Foundation
import Speech

/// Tails a 16 kHz mono PCM16 file and emits volatile plus final SpeechTranscriber results.
final class AppleLiveSpeechSession {
    private let lock = NSLock()
    private var stopRequested = false
    private var task: Task<Void, Never>?

    func start(
        pcmURL: URL,
        localeIdentifier: String,
        onEvent: @escaping (LiveCaptionStreamEvent) -> Void
    ) {
        lock.lock()
        stopRequested = false
        lock.unlock()
        task = Task {
            do {
                try await self.run(pcmURL: pcmURL, localeIdentifier: localeIdentifier, onEvent: onEvent)
                onEvent(.finished)
            } catch {
                onEvent(.failed(error.localizedDescription))
            }
        }
    }

    func requestStop() {
        lock.lock()
        stopRequested = true
        lock.unlock()
    }

    private func shouldStop() -> Bool {
        lock.lock()
        let stop = stopRequested
        lock.unlock()
        return stop
    }

    private func run(
        pcmURL: URL,
        localeIdentifier: String,
        onEvent: @escaping (LiveCaptionStreamEvent) -> Void
    ) async throws {
        guard SpeechTranscriber.isAvailable else {
            throw LiveSpeechError.unavailable
        }
        let locale = Locale(identifier: localeIdentifier)
        guard let supported = await SpeechTranscriber.supportedLocale(equivalentTo: locale) else {
            throw LiveSpeechError.localeUnsupported(localeIdentifier)
        }
        let transcriber = SpeechTranscriber(
            locale: supported,
            transcriptionOptions: [],
            reportingOptions: [.volatileResults],
            attributeOptions: [.audioTimeRange]
        )
        try await Self.installAssetsIfNeeded(for: transcriber)

        let analyzer = SpeechAnalyzer(modules: [transcriber])
        let sourceFormat = AVAudioFormat(
            commonFormat: .pcmFormatInt16,
            sampleRate: 16_000,
            channels: 1,
            interleaved: true
        )
        guard let sourceFormat else {
            throw LiveSpeechError.unreadableAudio
        }
        let analyzerFormat = await SpeechAnalyzer.bestAvailableAudioFormat(
            compatibleWith: [transcriber],
            considering: sourceFormat
        ) ?? sourceFormat
        let converter = try Self.makeConverter(from: sourceFormat, to: analyzerFormat)
        try await analyzer.prepareToAnalyze(in: analyzerFormat)
        onEvent(.ready)

        let (inputSequence, inputBuilder) = AsyncStream.makeStream(of: AnalyzerInput.self)
        do {
            try await withThrowingTaskGroup(of: Void.self) { group in
                group.addTask {
                    for try await result in transcriber.results {
                        try Task.checkCancellation()
                        Self.emit(result, onEvent: onEvent)
                    }
                }
                group.addTask {
                    async let analysis: CMTime? = analyzer.analyzeSequence(inputSequence)
                    try await self.pump(
                        pcmURL: pcmURL,
                        sourceFormat: sourceFormat,
                        analyzerFormat: analyzerFormat,
                        converter: converter,
                        inputBuilder: inputBuilder
                    )
                    inputBuilder.finish()
                    if let last = try await analysis {
                        try await analyzer.finalizeAndFinish(through: last)
                    } else {
                        await analyzer.cancelAndFinishNow()
                    }
                }
                try await group.waitForAll()
            }
        } catch {
            inputBuilder.finish()
            await analyzer.cancelAndFinishNow()
            throw error
        }
    }

    private static func installAssetsIfNeeded(for transcriber: SpeechTranscriber) async throws {
        let status = await AssetInventory.status(forModules: [transcriber])
        if status == .installed {
            return
        }
        if status == .unsupported {
            throw LiveSpeechError.localeUnsupported(transcriber.selectedLocales.first?.identifier ?? "")
        }
        if let request = try await AssetInventory.assetInstallationRequest(supporting: [transcriber]) {
            try await request.downloadAndInstall()
            return
        }
    }

    private static func emit(
        _ result: SpeechTranscriber.Result,
        onEvent: @escaping (LiveCaptionStreamEvent) -> Void
    ) {
        let text = String(result.text.characters)
        if result.isFinal {
            let start = result.range.start.seconds
            let end = result.range.end.seconds
            onEvent(.finalSegment(start: start, end: end, text: text))
        } else {
            onEvent(.partialReplace(text))
        }
    }

    private static func makeConverter(from source: AVAudioFormat, to target: AVAudioFormat) throws -> AVAudioConverter? {
        let sameRate = source.sampleRate == target.sampleRate
        let sameChannels = source.channelCount == target.channelCount
        let sameCommon = source.commonFormat == target.commonFormat
        let sameInterleaved = source.isInterleaved == target.isInterleaved
        if sameRate && sameChannels && sameCommon && sameInterleaved {
            return nil
        }
        guard let converter = AVAudioConverter(from: source, to: target) else {
            throw LiveSpeechError.unreadableAudio
        }
        return converter
    }

    private func pump(
        pcmURL: URL,
        sourceFormat: AVAudioFormat,
        analyzerFormat: AVAudioFormat,
        converter: AVAudioConverter?,
        inputBuilder: AsyncStream<AnalyzerInput>.Continuation
    ) async throws {
        let fd = try await openPCM(at: pcmURL)
        defer { Darwin.close(fd) }
        let framesPerChunk = 1600
        let chunkBytes = framesPerChunk * 2
        var pending = Data()
        var samplesFed: Int64 = 0
        var draining = false
        while true {
            if !draining && shouldStop() {
                draining = true
            }
            var buf = [UInt8](repeating: 0, count: 8192)
            let (readCount, readErrno) = buf.withUnsafeMutableBytes { raw -> (Int, Int32) in
                guard let base = raw.baseAddress else { return (-1, EINVAL) }
                let n = Darwin.read(fd, base, raw.count)
                return (n, n < 0 ? errno : 0)
            }
            if readCount > 0 {
                pending.append(contentsOf: buf.prefix(readCount))
            } else if readCount == 0 {
                if draining {
                    break
                }
                try await Task.sleep(nanoseconds: 40_000_000)
            } else if readErrno != EINTR && readErrno != EAGAIN {
                throw LiveSpeechError.unreadableAudio
            }

            while pending.count >= chunkBytes {
                let chunk = pending.prefix(chunkBytes)
                pending.removeFirst(chunkBytes)
                if let input = makeInput(
                    bytes: Data(chunk),
                    sourceFormat: sourceFormat,
                    analyzerFormat: analyzerFormat,
                    converter: converter,
                    samplesFed: samplesFed
                ) {
                    inputBuilder.yield(input.input)
                    samplesFed += Int64(input.consumedFrames)
                }
            }
        }

        let even = pending.count - (pending.count % 2)
        if even > 0 {
            let tail = pending.prefix(even)
            if let input = makeInput(
                bytes: Data(tail),
                sourceFormat: sourceFormat,
                analyzerFormat: analyzerFormat,
                converter: converter,
                samplesFed: samplesFed
            ) {
                inputBuilder.yield(input.input)
                samplesFed += Int64(input.consumedFrames)
            }
        }
        if let converter,
           let tailBuffer = AVAudioPCMBuffer(pcmFormat: analyzerFormat, frameCapacity: 4096) {
            var error: NSError?
            let status = converter.convert(to: tailBuffer, error: &error) { _, outStatus in
                outStatus.pointee = .endOfStream
                return nil
            }
            if status != .error, tailBuffer.frameLength > 0 {
                let start = CMTime(value: samplesFed, timescale: 16_000)
                inputBuilder.yield(AnalyzerInput(buffer: tailBuffer, bufferStartTime: start))
            }
        }
    }

    private func openPCM(at url: URL) async throws -> Int32 {
        let deadline = Date().addingTimeInterval(3)
        while true {
            try Task.checkCancellation()
            let fd = open(url.path, O_RDONLY | O_NOFOLLOW | O_CLOEXEC)
            if fd >= 0 {
                return fd
            }
            if shouldStop() || errno != ENOENT || Date() >= deadline {
                throw LiveSpeechError.unreadableAudio
            }
            try await Task.sleep(nanoseconds: 50_000_000)
        }
    }

    private func makeInput(
        bytes: Data,
        sourceFormat: AVAudioFormat,
        analyzerFormat: AVAudioFormat,
        converter: AVAudioConverter?,
        samplesFed: Int64
    ) -> (input: AnalyzerInput, consumedFrames: AVAudioFrameCount)? {
        let frames = AVAudioFrameCount(bytes.count / 2)
        guard frames > 0,
              let source = AVAudioPCMBuffer(pcmFormat: sourceFormat, frameCapacity: frames) else {
            return nil
        }
        source.frameLength = frames
        let buffers = UnsafeMutableAudioBufferListPointer(source.mutableAudioBufferList)
        guard let first = buffers.first, let destination = first.mData else {
            return nil
        }
        bytes.withUnsafeBytes { raw in
            guard let base = raw.baseAddress else { return }
            memcpy(destination, base, bytes.count)
        }

        let output: AVAudioPCMBuffer
        if let converter {
            guard sourceFormat.sampleRate.isFinite, sourceFormat.sampleRate > 0,
                  analyzerFormat.sampleRate.isFinite, analyzerFormat.sampleRate > 0 else {
                return nil
            }
            let ratio = analyzerFormat.sampleRate / sourceFormat.sampleRate
            let estimated = (Double(frames) * ratio).rounded(.up) + 32
            guard estimated.isFinite else { return nil }
            let capacity = AVAudioFrameCount(max(32, min(1_000_000, estimated)))
            guard let converted = AVAudioPCMBuffer(pcmFormat: analyzerFormat, frameCapacity: capacity) else {
                return nil
            }
            var supplied = false
            var error: NSError?
            let status = converter.convert(to: converted, error: &error) { _, outStatus in
                if supplied {
                    outStatus.pointee = .noDataNow
                    return nil
                }
                supplied = true
                outStatus.pointee = .haveData
                return source
            }
            guard status != .error, converted.frameLength > 0 else {
                return nil
            }
            output = converted
        } else {
            output = source
        }

        let start = CMTime(value: samplesFed, timescale: 16_000)
        return (AnalyzerInput(buffer: output, bufferStartTime: start), frames)
    }
}

private enum LiveSpeechError: LocalizedError {
    case unavailable
    case localeUnsupported(String)
    case unreadableAudio

    var errorDescription: String? {
        switch self {
        case .unavailable:
            return "On-device SpeechTranscriber is not available on this Mac."
        case .localeUnsupported(let identifier):
            return "Locale \(identifier) is not supported by the on-device transcriber."
        case .unreadableAudio:
            return "Could not read the live PCM recording."
        }
    }
}
