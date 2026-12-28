import AVFoundation
import CoreGraphics
import CoreMedia
import Foundation
import ScreenCaptureKit

enum StopReason: Sendable {
    case enter
    case interrupt
    case terminate
    case streamStopped(Error?)
    case writerFailed(Error?)
}

final class StopCoordinator: @unchecked Sendable {
    private let lock = NSLock()
    private var reason: StopReason?
    private var continuation: CheckedContinuation<StopReason, Never>?

    func trigger(_ newReason: StopReason) {
        let cont: CheckedContinuation<StopReason, Never>?
        lock.lock()
        if reason == nil {
            reason = newReason
            cont = continuation
            continuation = nil
        } else {
            cont = nil
        }
        lock.unlock()
        cont?.resume(returning: newReason)
    }

    func wait() async -> StopReason {
        await withCheckedContinuation { cont in
            let existing: StopReason?
            lock.lock()
            if let recordedReason = reason {
                existing = recordedReason
            } else {
                existing = nil
                continuation = cont
            }
            lock.unlock()
            if let existing {
                cont.resume(returning: existing)
            }
        }
    }
}


final class CommandState: @unchecked Sendable {
    var pendingInput: [UInt8] = []
    var lastWasCR = false
    /// Called with true for "pause", false for "resume".
    var onPauseCommand: ((Bool) -> Void)?
}

final class RecorderHolder: @unchecked Sendable {
    private let lock = NSLock()
    private weak var recorder: SystemAudioRecorder?
    private var pendingPause: Bool?

    func attach(_ recorder: SystemAudioRecorder) {
        let queued: Bool?
        lock.lock()
        self.recorder = recorder
        queued = pendingPause
        pendingPause = nil
        lock.unlock()
        if let queued {
            recorder.setPaused(queued)
        }
    }

    func setPaused(_ pause: Bool) {
        let target: SystemAudioRecorder?
        lock.lock()
        target = recorder
        if target == nil {
            pendingPause = pause
        }
        lock.unlock()
        target?.setPaused(pause)
    }
}

final class StopListeners: @unchecked Sendable {
    private let queue = DispatchQueue(label: "com.lecture-notes.stop-listeners")
    private let sigintSource: DispatchSourceSignal
    private let sigtermSource: DispatchSourceSignal
    private let stdinSource: DispatchSourceRead?
    /// Shared with the stdin handler (cannot capture self during init).
    let commandState = CommandState()



    init(stopCoordinator: StopCoordinator, onPauseCommand: ((Bool) -> Void)? = nil) {
        // Assign pause handler before resuming the stdin source so no early command is dropped.
        commandState.onPauseCommand = onPauseCommand

        // Handle Ctrl-C (SIGINT), SIGTERM, and pressing Enter cleanly so the .m4a file is finalized.
        signal(SIGINT, SIG_IGN)
        signal(SIGTERM, SIG_IGN)

        let sigintSource = DispatchSource.makeSignalSource(signal: SIGINT, queue: queue)
        sigintSource.setEventHandler {
            stopCoordinator.trigger(.interrupt)
        }
        sigintSource.resume()
        self.sigintSource = sigintSource

        let sigtermSource = DispatchSource.makeSignalSource(signal: SIGTERM, queue: queue)
        sigtermSource.setEventHandler {
            stopCoordinator.trigger(.terminate)
        }
        sigtermSource.resume()
        self.sigtermSource = sigtermSource

        let isTTY = isatty(STDIN_FILENO) != 0
        var st = stat()
        let isPipe = !isTTY && fstat(STDIN_FILENO, &st) == 0 && (st.st_mode & S_IFMT) == S_IFIFO

        if isTTY || isPipe {
            let source = DispatchSource.makeReadSource(fileDescriptor: STDIN_FILENO, queue: queue)
            let commandState = self.commandState
            source.setEventHandler { [weak source, commandState] in
                var buffer = [UInt8](repeating: 0, count: 256)
                let bytesRead = read(STDIN_FILENO, &buffer, buffer.count)
                if bytesRead < 0 {
                    if errno == EINTR || errno == EAGAIN {
                        return
                    }
                    source?.cancel()
                    stopCoordinator.trigger(.enter)
                } else if bytesRead == 0 {
                    source?.cancel()
                    stopCoordinator.trigger(.enter)
                } else {
                    // Line commands: "pause" / "resume" toggle pause; any other line
                    // (including the bare newline the app sends to stop) stops recording.
                    commandState.pendingInput.append(contentsOf: buffer[0..<bytesRead])
                    if commandState.pendingInput.count > 4096 {
                        commandState.pendingInput.removeAll(keepingCapacity: false)
                        commandState.lastWasCR = false
                        return
                    }
                    if commandState.lastWasCR {
                        commandState.lastWasCR = false
                        if commandState.pendingInput.first == UInt8(ascii: "\n") {
                            commandState.pendingInput.removeFirst()
                        }
                    }
                    while let idx = commandState.pendingInput.firstIndex(where: { $0 == UInt8(ascii: "\n") || $0 == UInt8(ascii: "\r") }) {
                        let sep = commandState.pendingInput[idx]
                        let lineBytes = Array(commandState.pendingInput[..<idx])
                        var removeEnd = idx
                        if sep == UInt8(ascii: "\r") {
                            if idx + 1 < commandState.pendingInput.count {
                                if commandState.pendingInput[idx + 1] == UInt8(ascii: "\n") {
                                    removeEnd = idx + 1
                                }
                            } else {
                                commandState.lastWasCR = true
                            }
                        }
                        commandState.pendingInput.removeSubrange(...removeEnd)
                        let line = String(decoding: lineBytes, as: UTF8.self).trimmingCharacters(in: .whitespaces)
                        switch line {
                        case "pause":
                            commandState.onPauseCommand?(true)
                        case "resume":
                            commandState.onPauseCommand?(false)
                        default:
                            source?.cancel()
                            stopCoordinator.trigger(.enter)
                            return
                        }
                    }
                }
            }
            source.resume()
            self.stdinSource = source
        } else {
            self.stdinSource = nil
        }

    }

    func cancel() {
        sigintSource.cancel()
        sigtermSource.cancel()
        stdinSource?.cancel()
    }
}

struct RecordingSummary: Sendable {
    let url: URL
    let capturedFrames: Int
    let durationSeconds: Double
}

@available(macOS 13.0, *)
final class SystemAudioRecorder: NSObject, SCStreamOutput, SCStreamDelegate, @unchecked Sendable {
    let audioQueue = DispatchQueue(label: "com.lecture-notes.audio-writer")
    let discardQueue = DispatchQueue(label: "com.lecture-notes.video-discard")

    private let outputURL: URL
    private let assetWriter: AVAssetWriter
    private let audioInput: AVAssetWriterInput
    private let stopCoordinator: StopCoordinator

    private var hasStartedSession = false
    private var isFinishing = false
    private var firstPTS: CMTime?
    private var lastEndPTS: CMTime?
    private var lastAppendedPTS: CMTime?
    private var lastAppendedWritePTS: CMTime?
    private var appendedBufferCount = 0
    private var writerError: Error?
    private var pcmWriter: LivePCMWriter?
    var livePCMURL: URL? { pcmWriter?.url }

    // Pause / resume. While paused, incoming audio is dropped. After resume, later
    // buffers are shifted back in time by the paused gap so the file stays continuous.
    private var isPaused = false
    private var needsRetimeAfterResume = false
    private var timeShift = CMTime.zero
    private var lastWrittenEndAdjusted: CMTime?
    private(set) var pausedSecondsTotal = 0.0
    private var pauseBeganPTS: CMTime?

    // Live audio level metering (throttled stdout updates for UI meter / silence alert).
    private var lastLevelEmitUptime: TimeInterval = 0
    private let levelEmitInterval: TimeInterval = 0.15

    init(outputURL: URL, sampleRate: Int = 48_000, channelCount: Int = 2, stopCoordinator: StopCoordinator) throws {
        self.outputURL = outputURL
        self.stopCoordinator = stopCoordinator

        let writer = try AVAssetWriter(outputURL: outputURL, fileType: .m4a)
        let audioSettings: [String: Any] = [
            AVFormatIDKey: kAudioFormatMPEG4AAC,
            AVSampleRateKey: sampleRate,
            AVNumberOfChannelsKey: channelCount,
            AVEncoderBitRateKey: 128_000,
        ]
        let input = AVAssetWriterInput(mediaType: .audio, outputSettings: audioSettings)
        input.expectsMediaDataInRealTime = true

        guard writer.canAdd(input) else {
            throw NSError(
                domain: "LectureRecorder",
                code: 1,
                userInfo: [NSLocalizedDescriptionKey: "Could not configure AAC audio output for AVAssetWriter."]
            )
        }
        writer.add(input)
        // Write movie fragments so the file can be read while recording (live transcript).
        writer.movieFragmentInterval = CMTime(seconds: 1, preferredTimescale: 600)

        guard writer.startWriting() else {
            throw writer.error ?? NSError(
                domain: "LectureRecorder",
                code: 2,
                userInfo: [NSLocalizedDescriptionKey: "Could not start writing audio file at \(outputURL.path)."]
            )
        }

        self.assetWriter = writer
        self.audioInput = input
        super.init()
        if let sidecar = LivePCMWriter(alongside: outputURL) {
            self.pcmWriter = sidecar
        } else {
            fputs("Live PCM sidecar unavailable; live captions will use chunked transcription.\n", stderr)
        }
    }

    func stream(_ stream: SCStream, didOutputSampleBuffer sampleBuffer: CMSampleBuffer, of type: SCStreamOutputType) {
        // Ignore screen frames and anything other than system playback audio.
        guard type == .audio else { return }
        guard !isFinishing else { return }

        guard CMSampleBufferIsValid(sampleBuffer),
              CMSampleBufferDataIsReady(sampleBuffer),
              CMSampleBufferGetNumSamples(sampleBuffer) > 0 else {
            return
        }

        let pts = CMSampleBufferGetPresentationTimeStamp(sampleBuffer)
        guard pts.isValid, !pts.isIndefinite else { return }

        if let lastAppendedPTS, CMTimeCompare(pts, lastAppendedPTS) <= 0 {
            return
        }

        if isPaused {
            return
        }

        guard assetWriter.status == .writing else {
            if assetWriter.status == .failed, writerError == nil {
                writerError = assetWriter.error
                stopCoordinator.trigger(.writerFailed(assetWriter.error))
            }
            return
        }

        guard audioInput.isReadyForMoreMediaData else { return }

        var bufferToWrite = sampleBuffer
        var writePTS = pts
        if needsRetimeAfterResume {
            needsRetimeAfterResume = false
            if let lastEnd = lastWrittenEndAdjusted {
                timeShift = CMTimeSubtract(pts, lastEnd)
            }
            if let pauseBeganPTS {
                let gap = CMTimeGetSeconds(CMTimeSubtract(pts, pauseBeganPTS))
                if gap.isFinite && gap > 0 { pausedSecondsTotal += gap }
            }
            pauseBeganPTS = nil
        }
        if CMTimeCompare(timeShift, .zero) != 0 {
            writePTS = CMTimeSubtract(pts, timeShift)
            guard let retimed = SystemAudioRecorder.retimed(sampleBuffer, shift: timeShift) else { return }
            bufferToWrite = retimed
        }

        if let lastAppendedWritePTS, CMTimeCompare(writePTS, lastAppendedWritePTS) <= 0 {
            return
        }

        if !hasStartedSession {
            assetWriter.startSession(atSourceTime: writePTS)
            firstPTS = writePTS
            hasStartedSession = true
        }

        let now = ProcessInfo.processInfo.systemUptime
        if now - lastLevelEmitUptime >= levelEmitInterval {
            lastLevelEmitUptime = now
            let level = SystemAudioRecorder.computeRMSLevel(from: sampleBuffer)
            print(String(format: "AUDIO_LEVEL %.4f", level))
            fflush(stdout)
        }

        if audioInput.append(bufferToWrite) {
            pcmWriter?.append(sampleBuffer: bufferToWrite)
            lastAppendedPTS = pts
            lastAppendedWritePTS = writePTS
            let duration = CMSampleBufferGetDuration(sampleBuffer)
            if duration.isValid, !duration.isIndefinite {
                lastEndPTS = CMTimeAdd(writePTS, duration)
            } else {
                lastEndPTS = writePTS
            }
            lastWrittenEndAdjusted = lastEndPTS
            appendedBufferCount += 1
        } else if assetWriter.status == .failed {
            writerError = assetWriter.error
            stopCoordinator.trigger(.writerFailed(assetWriter.error))
        }
    }

    func stream(_ stream: SCStream, didStopWithError error: Error) {
        stopCoordinator.trigger(.streamStopped(error))
    }

    /// Pause or resume writing. Runs on the audio queue so it is ordered with incoming buffers.
    func setPaused(_ pause: Bool) {
        audioQueue.async {
            guard !self.isFinishing else { return }
            if pause {
                guard !self.isPaused else { return }
                self.isPaused = true
                self.pauseBeganPTS = self.lastAppendedPTS
                print("Paused.")
                print("AUDIO_LEVEL 0.0000")
            } else {
                guard self.isPaused else { return }
                self.isPaused = false
                self.needsRetimeAfterResume = true
                print("Resumed.")
            }
            fflush(stdout)
        }
    }

    private static func retimed(_ sampleBuffer: CMSampleBuffer, shift: CMTime) -> CMSampleBuffer? {
        var count: CMItemCount = 0
        guard CMSampleBufferGetSampleTimingInfoArray(sampleBuffer, entryCount: 0, arrayToFill: nil, entriesNeededOut: &count) == noErr else {
            return nil
        }
        var timings = [CMSampleTimingInfo](repeating: CMSampleTimingInfo(), count: max(Int(count), 1))
        if count > 0 {
            guard CMSampleBufferGetSampleTimingInfoArray(sampleBuffer, entryCount: count, arrayToFill: &timings, entriesNeededOut: &count) == noErr else {
                return nil
            }
        }
        for i in timings.indices {
            if timings[i].presentationTimeStamp.isValid {
                timings[i].presentationTimeStamp = CMTimeSubtract(timings[i].presentationTimeStamp, shift)
            }
            if timings[i].decodeTimeStamp.isValid {
                timings[i].decodeTimeStamp = CMTimeSubtract(timings[i].decodeTimeStamp, shift)
            }
        }
        var out: CMSampleBuffer?
        let status = CMSampleBufferCreateCopyWithNewTiming(
            allocator: kCFAllocatorDefault,
            sampleBuffer: sampleBuffer,
            sampleTimingEntryCount: count,
            sampleTimingArray: &timings,
            sampleBufferOut: &out
        )
        return status == noErr ? out : nil
    }

    static func computeRMSLevel(from sampleBuffer: CMSampleBuffer) -> Float {
        guard let formatDescription = CMSampleBufferGetFormatDescription(sampleBuffer),
              let asbdPtr = CMAudioFormatDescriptionGetStreamBasicDescription(formatDescription) else {
            return 0.0
        }

        let asbd = asbdPtr.pointee
        guard asbd.mFormatID == kAudioFormatLinearPCM else {
            return 0.0
        }

        let isFloat = (asbd.mFormatFlags & kAudioFormatFlagIsFloat) != 0 && asbd.mBitsPerChannel == 32
        let isInt16 = (asbd.mFormatFlags & kAudioFormatFlagIsSignedInteger) != 0 && asbd.mBitsPerChannel == 16
        guard isFloat || isInt16 else {
            return 0.0
        }

        var bufferListSizeNeeded = 0
        let sizeStatus = CMSampleBufferGetAudioBufferListWithRetainedBlockBuffer(
            sampleBuffer,
            bufferListSizeNeededOut: &bufferListSizeNeeded,
            bufferListOut: nil,
            bufferListSize: 0,
            blockBufferAllocator: nil,
            blockBufferMemoryAllocator: nil,
            flags: 0,
            blockBufferOut: nil
        )
        guard sizeStatus == noErr, bufferListSizeNeeded > 0 else {
            return 0.0
        }

        let rawPtr = UnsafeMutableRawPointer.allocate(
            byteCount: bufferListSizeNeeded,
            alignment: MemoryLayout<AudioBufferList>.alignment
        )
        defer { rawPtr.deallocate() }
        let audioBufferListPtr = rawPtr.bindMemory(to: AudioBufferList.self, capacity: 1)

        var blockBuffer: CMBlockBuffer?
        let status = CMSampleBufferGetAudioBufferListWithRetainedBlockBuffer(
            sampleBuffer,
            bufferListSizeNeededOut: nil,
            bufferListOut: audioBufferListPtr,
            bufferListSize: bufferListSizeNeeded,
            blockBufferAllocator: kCFAllocatorDefault,
            blockBufferMemoryAllocator: kCFAllocatorDefault,
            flags: kCMSampleBufferFlag_AudioBufferList_Assure16ByteAlignment,
            blockBufferOut: &blockBuffer
        )
        guard status == noErr else {
            return 0.0
        }

        return withExtendedLifetime(blockBuffer) {
            let buffers = UnsafeMutableAudioBufferListPointer(audioBufferListPtr)
            var sumOfSquares = 0.0
            var sampleCount = 0

            for audioBuffer in buffers {
                guard let data = audioBuffer.mData, audioBuffer.mDataByteSize > 0 else {
                    continue
                }

                if isFloat {
                    let count = Int(audioBuffer.mDataByteSize) / MemoryLayout<Float>.size
                    guard count > 0 else { continue }
                    let samples = data.bindMemory(to: Float.self, capacity: count)
                    for i in 0..<count {
                        let s = Double(samples[i])
                        if s.isFinite {
                            sumOfSquares += s * s
                            sampleCount += 1
                        }
                    }
                } else if isInt16 {
                    let count = Int(audioBuffer.mDataByteSize) / MemoryLayout<Int16>.size
                    guard count > 0 else { continue }
                    let samples = data.bindMemory(to: Int16.self, capacity: count)
                    for i in 0..<count {
                        let s = Double(samples[i]) / 32768.0
                        sumOfSquares += s * s
                        sampleCount += 1
                    }
                }
            }

            guard sampleCount > 0 else {
                return 0.0
            }

            let rms = Float(sqrt(sumOfSquares / Double(sampleCount)))
            guard rms.isFinite else {
                return 0.0
            }
            return min(max(rms, 0.0), 1.0)
        }
    }

    func cancel() {
        let pcmURL: URL? = audioQueue.sync {
            isFinishing = true
            assetWriter.cancelWriting()
            let url = pcmWriter?.url
            pcmWriter?.close()
            pcmWriter = nil
            return url
        }
        try? FileManager.default.removeItem(at: outputURL)
        if let pcmURL {
            try? FileManager.default.removeItem(at: pcmURL)
        }
    }

    func finish() async throws -> RecordingSummary {
        let state: (started: Bool, count: Int, duration: Double, priorError: Error?) = audioQueue.sync {
            isFinishing = true
            pcmWriter?.close()
            let duration: Double
            if let firstPTS, let lastEndPTS {
                let seconds = CMTimeGetSeconds(CMTimeSubtract(lastEndPTS, firstPTS))
                duration = seconds.isFinite && seconds > 0 ? seconds : 0
            } else {
                duration = 0
            }
            if hasStartedSession && assetWriter.status == .writing {
                audioInput.markAsFinished()
            }
            return (hasStartedSession, appendedBufferCount, duration, writerError)
        }

        if !state.started || state.count == 0 {
            assetWriter.cancelWriting()
            try? FileManager.default.removeItem(at: outputURL)
            if let pcmURL = pcmWriter?.url {
                try? FileManager.default.removeItem(at: pcmURL)
            }
            pcmWriter = nil
            if let priorError = state.priorError {
                throw priorError
            }
            return RecordingSummary(url: outputURL, capturedFrames: 0, durationSeconds: 0)
        }

        if assetWriter.status == .writing {
            await assetWriter.finishWriting()
        }

        if assetWriter.status == .completed {
            return RecordingSummary(
                url: outputURL,
                capturedFrames: state.count,
                durationSeconds: state.duration
            )
        }

        throw assetWriter.error ?? state.priorError ?? NSError(
            domain: "LectureRecorder",
            code: 3,
            userInfo: [NSLocalizedDescriptionKey: "Failed to finalize audio file (status: \(assetWriter.status.rawValue))."]
        )
    }
}

@available(macOS 13.0, *)
@main
struct LectureRecorderCLI {
    static var recordingsDirectory: URL { LectureNotesPaths.recordingsDirectoryURL }

    static func main() async {
        // Check permission first without attempting to bypass or alter system settings.
        guard CGPreflightScreenCaptureAccess() else {
            printPermissionRequiredAndExit()
        }

        let content: SCShareableContent
        do {
            content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: false)
        } catch {
            if isPermissionError(error) {
                printPermissionRequiredAndExit()
            }
            fputs("Error: Could not access ScreenCaptureKit content: \(error.localizedDescription)\n", stderr)
            exit(1)
        }

        guard let display = content.displays.first else {
            fputs("Error: No display found. ScreenCaptureKit requires an active display to capture system audio.\n", stderr)
            exit(1)
        }

        let outputURL: URL
        do {
            try FileManager.default.createDirectory(
                at: recordingsDirectory,
                withIntermediateDirectories: true,
                attributes: [.posixPermissions: 0o700]
            )
            outputURL = uniqueOutputURL(in: recordingsDirectory)
        } catch {
            fputs("Error: Could not prepare recordings directory \(recordingsDirectory.path): \(error.localizedDescription)\n", stderr)
            exit(1)
        }

        let stopCoordinator = StopCoordinator()
        let recorderHolder = RecorderHolder()
        let stopListeners = StopListeners(stopCoordinator: stopCoordinator) { pause in
            recorderHolder.setPaused(pause)
        }
        let recorder: SystemAudioRecorder
        do {
            recorder = try SystemAudioRecorder(outputURL: outputURL, stopCoordinator: stopCoordinator)
        } catch {
            stopListeners.cancel()
            fputs("Error: Could not initialize audio file writer: \(error.localizedDescription)\n", stderr)
            exit(1)
        }
        recorderHolder.attach(recorder)

        let filter = SCContentFilter(display: display, excludingWindows: [])
        let config = SCStreamConfiguration()
        config.capturesAudio = true
        config.excludesCurrentProcessAudio = true
        config.sampleRate = 48_000
        config.channelCount = 2
        if #available(macOS 15.0, *) {
            // Explicitly disable microphone capture so only Mac playback audio is recorded.
            config.captureMicrophone = false
        }
        // Minimal video settings because we only record audio.
        config.width = 2
        config.height = 2
        config.minimumFrameInterval = CMTime(value: 1, timescale: 1)
        config.queueDepth = 3

        let stream = SCStream(filter: filter, configuration: config, delegate: recorder)

        do {
            try stream.addStreamOutput(recorder, type: .audio, sampleHandlerQueue: recorder.audioQueue)
            try stream.addStreamOutput(recorder, type: .screen, sampleHandlerQueue: recorder.discardQueue)
            try await stream.startCapture()
        } catch {
            stopListeners.cancel()
            recorder.cancel()
            if isPermissionError(error) {
                printPermissionRequiredAndExit()
            }
            fputs("Error: Failed to start system audio capture: \(error.localizedDescription)\n", stderr)
            exit(1)
        }

        print("Recording Mac system audio (playback only, microphone off)...")
        print("Output file: \(outputURL.path)")
        if let pcmURL = recorder.livePCMURL {
            print("Live PCM: \(pcmURL.path)")
        }
        print("Press Command-Shift-S to stop recording.")
        fflush(stdout)

        let stopReason = await stopCoordinator.wait()

        stopListeners.cancel()

        switch stopReason {
        case .interrupt:
            print("\nStopping recording...")
        case .enter, .terminate:
            print("Stopping recording...")
        case .streamStopped(let error):
            if let error, isPermissionError(error) {
                try? await stream.stopCapture()
                _ = try? await recorder.finish()
                printPermissionRequiredAndExit()
            }
            if let error {
                fputs("\nCapture stream stopped by system: \(error.localizedDescription)\n", stderr)
            } else {
                print("\nCapture stream stopped.")
            }
        case .writerFailed(let error):
            fputs("\nAudio writer encountered an error: \(error?.localizedDescription ?? "Unknown error")\n", stderr)
        }
        fflush(stdout)

        do {
            try await stream.stopCapture()
        } catch {
            // Ignore errors if the stream was already stopped by the system.
        }

        do {
            let summary = try await recorder.finish()
            if summary.capturedFrames == 0 {
                fputs("No audio was captured; no recording file was saved.\n", stderr)
                exit(1)
            }
            try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: summary.url.path)
            let sizeText = formattedFileSize(at: summary.url)
            let durationText = formattedDuration(summary.durationSeconds)
            print("Saved recording: \(summary.url.path) (\(durationText), \(sizeText))")
        } catch {
            fputs("Error: Could not save recording: \(error.localizedDescription)\n", stderr)
            exit(1)
        }
    }

    static func uniqueOutputURL(in directory: URL) -> URL {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = .current
        formatter.dateFormat = "yyyy-MM-dd_HH-mm-ss"
        let timestamp = formatter.string(from: Date())

        let baseName = "lecture-\(timestamp)"
        var candidate = directory.appendingPathComponent("\(baseName).m4a")
        var counter = 0
        while FileManager.default.fileExists(atPath: candidate.path) {
            counter += 1
            let suffix = String(UUID().uuidString.prefix(6)).lowercased()
            candidate = directory.appendingPathComponent("\(baseName)-\(counter)-\(suffix).m4a")
        }
        return candidate
    }

    static func isPermissionError(_ error: Error) -> Bool {
        let nsError = error as NSError
        if nsError.domain == SCStreamErrorDomain {
            return nsError.code == SCStreamError.userDeclined.rawValue ||
                   nsError.code == SCStreamError.missingEntitlements.rawValue
        }
        return false
    }

    static func printPermissionRequiredAndExit() -> Never {
        let message = """
        Error: Screen & System Audio Recording permission is required to record Mac playback audio.

        To allow Wondernotes to record Mac audio:
          1. Open System Settings > Privacy & Security > Screen & System Audio Recording
          2. Turn on the switch next to Wondernotes (or click + to add Wondernotes from Applications)
          3. Click Quit & Reopen when macOS asks, then try recording again
        """
        fputs(message + "\n", stderr)
        exit(1)
    }

    static func formattedDuration(_ seconds: Double) -> String {
        let totalSeconds = max(0, Int(seconds.rounded()))
        let hours = totalSeconds / 3600
        let minutes = (totalSeconds % 3600) / 60
        let secs = totalSeconds % 60
        if hours > 0 {
            return String(format: "%d:%02d:%02d", hours, minutes, secs)
        }
        return String(format: "%02d:%02d", minutes, secs)
    }

    static func formattedFileSize(at url: URL) -> String {
        guard let values = try? url.resourceValues(forKeys: [.fileSizeKey]),
              let bytes = values.fileSize else {
            return "unknown size"
        }
        let formatter = ByteCountFormatter()
        formatter.countStyle = .file
        return formatter.string(fromByteCount: Int64(bytes))
    }
}
