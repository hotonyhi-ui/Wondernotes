import AVFoundation
import CoreMedia
import Darwin
import Foundation

/// Writes 16 kHz mono PCM16 beside a recording so a live transcriber can tail it.
final class LivePCMWriter {
    static let sampleRate: Double = 16_000
    static let channels: AVAudioChannelCount = 1

    let url: URL
    private let targetFormat: AVAudioFormat
    private var fd: Int32 = -1
    private var converter: AVAudioConverter?
    private var sourceFormat: AVAudioFormat?
    private let lock = NSLock()

    init?(alongside recordingURL: URL) {
        let sidecar = recordingURL.deletingPathExtension().appendingPathExtension("pcm")
        guard let format = AVAudioFormat(
            commonFormat: .pcmFormatInt16,
            sampleRate: Self.sampleRate,
            channels: Self.channels,
            interleaved: true
        ) else {
            return nil
        }
        self.url = sidecar
        self.targetFormat = format
        let opened = open(sidecar.path, O_WRONLY | O_CREAT | O_TRUNC | O_CLOEXEC | O_NOFOLLOW, 0o600)
        guard opened >= 0 else {
            return nil
        }
        self.fd = opened
    }

    deinit {
        close()
    }

    func append(sampleBuffer: CMSampleBuffer) {
        guard let source = Self.pcmBuffer(from: sampleBuffer) else { return }
        append(buffer: source)
    }

    func append(buffer: AVAudioPCMBuffer) {
        guard buffer.frameLength > 0 else { return }
        lock.lock()
        defer { lock.unlock() }
        guard fd >= 0 else { return }
        guard let output = convert(buffer) else { return }
        write(output)
    }

    func close() {
        lock.lock()
        flushConverterTailLocked()
        let current = fd
        fd = -1
        converter = nil
        sourceFormat = nil
        lock.unlock()
        if current >= 0 {
            _ = Darwin.fchmod(current, 0o600)
            Darwin.close(current)
        }
    }

    private func flushConverterTailLocked() {
        guard fd >= 0, let converter else { return }
        guard let output = AVAudioPCMBuffer(pcmFormat: targetFormat, frameCapacity: 4096) else { return }
        var error: NSError?
        let status = converter.convert(to: output, error: &error) { _, outStatus in
            outStatus.pointee = .endOfStream
            return nil
        }
        if status != .error, output.frameLength > 0 {
            write(output)
        }
    }

    private func convert(_ buffer: AVAudioPCMBuffer) -> AVAudioPCMBuffer? {
        guard buffer.format.sampleRate.isFinite, buffer.format.sampleRate > 0,
              targetFormat.sampleRate.isFinite, targetFormat.sampleRate > 0 else {
            return nil
        }
        if sourceFormat != buffer.format || converter == nil {
            if converter != nil {
                flushConverterTailLocked()
            }
            sourceFormat = buffer.format
            converter = AVAudioConverter(from: buffer.format, to: targetFormat)
        }
        guard let converter else { return nil }
        let ratio = targetFormat.sampleRate / buffer.format.sampleRate
        let estimated = Double(buffer.frameLength) * ratio
        guard estimated.isFinite else { return nil }
        let capacity = AVAudioFrameCount(max(32, min(1_000_000, estimated.rounded(.up) + 64)))
        guard let output = AVAudioPCMBuffer(pcmFormat: targetFormat, frameCapacity: capacity) else {
            return nil
        }
        var supplied = false
        var error: NSError?
        let status = converter.convert(to: output, error: &error) { _, outStatus in
            if supplied {
                outStatus.pointee = .noDataNow
                return nil
            }
            supplied = true
            outStatus.pointee = .haveData
            return buffer
        }
        if status == .error || output.frameLength == 0 {
            return nil
        }
        return output
    }

    private func write(_ buffer: AVAudioPCMBuffer) {
        guard fd >= 0 else { return }
        let buffers = UnsafeMutableAudioBufferListPointer(buffer.mutableAudioBufferList)
        guard let first = buffers.first, let data = first.mData else { return }
        let byteCount = Int(first.mDataByteSize)
        let even = byteCount - (byteCount % 2)
        guard even > 0 else { return }
        var offset = 0
        while offset < even {
            let written = Darwin.write(fd, data.advanced(by: offset), even - offset)
            if written > 0 {
                offset += written
            } else if written < 0 && errno == EINTR {
                continue
            } else {
                let current = fd
                fd = -1
                Darwin.close(current)
                fputs("Live PCM write failed; sidecar closed.\n", stderr)
                return
            }
        }
    }

    private static func pcmBuffer(from sampleBuffer: CMSampleBuffer) -> AVAudioPCMBuffer? {
        guard let formatDescription = CMSampleBufferGetFormatDescription(sampleBuffer),
              let asbdPointer = CMAudioFormatDescriptionGetStreamBasicDescription(formatDescription) else {
            return nil
        }
        var asbd = asbdPointer.pointee
        guard let format = AVAudioFormat(streamDescription: &asbd) else {
            return nil
        }
        let frames = AVAudioFrameCount(CMSampleBufferGetNumSamples(sampleBuffer))
        guard frames > 0, let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames) else {
            return nil
        }
        buffer.frameLength = frames
        let status = CMSampleBufferCopyPCMDataIntoAudioBufferList(
            sampleBuffer,
            at: 0,
            frameCount: Int32(frames),
            into: buffer.mutableAudioBufferList
        )
        guard status == noErr else { return nil }
        return buffer
    }
}
