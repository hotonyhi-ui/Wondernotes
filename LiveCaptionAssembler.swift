import Foundation

enum LiveCaptionStreamEvent: Equatable {
    case ready
    case partialReplace(String)
    case partialAppend(String)
    case finalSegment(start: Double, end: Double, text: String)
    case failed(String)
    case finished
}

/// Committed caption lines plus the hypothesis still being revised.
struct LiveCaptionAssembler: Equatable {
    private(set) var segments: [TranscriptTimedSegment] = []
    private(set) var partial: String = ""

    var displayText: String {
        let committed = segments
            .map(\.text)
            .filter { !$0.isEmpty }
            .joined(separator: " ")
        let open = partial.trimmingCharacters(in: .whitespacesAndNewlines)
        if committed.isEmpty {
            return open
        }
        if open.isEmpty {
            return committed
        }
        return committed + " " + open
    }

    mutating func replacePartial(_ text: String) {
        partial = text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    mutating func appendPartial(_ text: String) {
        guard !text.isEmpty else { return }
        partial += text
    }

    mutating func commitFinal(start: Double, end: Double, text: String) {
        partial = ""
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let safeStart = start.isFinite && start >= 0 ? start : 0
        let safeEnd = end.isFinite && end > safeStart ? end : safeStart + 0.01
        segments.append(TranscriptTimedSegment(start: safeStart, end: safeEnd, text: trimmed))
    }

    mutating func apply(_ event: LiveCaptionStreamEvent) {
        switch event {
        case .partialReplace(let text):
            replacePartial(text)
        case .partialAppend(let text):
            appendPartial(text)
        case .finalSegment(let start, let end, let text):
            commitFinal(start: start, end: end, text: text)
        case .ready, .failed, .finished:
            break
        }
    }
}
