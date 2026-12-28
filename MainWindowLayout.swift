import CoreGraphics
import Foundation

enum MainWindowLayout {
    static let defaultNotesWidth: CGFloat = 640
    static let defaultTranscriptWidth: CGFloat = 392
    static let defaultSummaryWidth: CGFloat = 320
    static let minNotesWidth: CGFloat = 540
    static let minTranscriptWidth: CGFloat = 220
    static let minSummaryWidth: CGFloat = 260
    static let maxTranscriptWidth: CGFloat = 640
    static let maxSummaryWidth: CGFloat = 480
    static let transcriptAlwaysVisible = false
    static let summaryInspectorOpenByDefault = false
    static let defaultPaneMode: PaneMode = .both

    enum PaneMode: String, Equatable {
        case notes
        case both
        case transcript
    }

    enum SearchReveal: Equatable {
        case highlightNotes
        case openSummaryInspector
        case highlightTranscript
        case none
    }

    static func showsNotes(in mode: PaneMode) -> Bool {
        mode != .transcript
    }

    static func showsTranscript(in mode: PaneMode) -> Bool {
        mode != .notes
    }

    static func transcriptAttachesToSidebar(in mode: PaneMode) -> Bool {
        mode == .transcript
    }

    static func paneModeAfterSearchReveal(_ reveal: SearchReveal, current: PaneMode) -> PaneMode {
        switch reveal {
        case .highlightNotes:
            return showsNotes(in: current) ? current : .both
        case .highlightTranscript:
            return showsTranscript(in: current) ? current : .both
        case .openSummaryInspector, .none:
            return current
        }
    }

    static func defaultWindowWidth(sidebarOpen: Bool, sidebarWidth: CGFloat, summaryOpen: Bool) -> CGFloat {
        (sidebarOpen ? sidebarWidth : 0)
            + defaultNotesWidth
            + defaultTranscriptWidth
            + (summaryOpen ? defaultSummaryWidth : 0)
    }

    static func minWindowWidth(
        sidebarOpen: Bool,
        minSidebarWidth: CGFloat,
        summaryOpen: Bool,
        paneMode: PaneMode = .both
    ) -> CGFloat {
        (sidebarOpen ? minSidebarWidth : 0)
            + (showsNotes(in: paneMode) ? minNotesWidth : 0)
            + (showsTranscript(in: paneMode) ? minTranscriptWidth : 0)
            + (summaryOpen ? minSummaryWidth : 0)
    }

    static func searchReveal(forSource source: String?, paneMode: PaneMode = .both) -> SearchReveal {
        _ = paneMode
        switch source {
        case "notes":
            return .highlightNotes
        case "summary":
            return .openSummaryInspector
        case "transcript":
            return .highlightTranscript
        case "title", nil:
            return .none
        default:
            return .none
        }
    }

    static func shouldOpenSummaryAfterMakeNote(status: String, notePath: String?) -> Bool {
        if status == "Note saved.", notePath != nil {
            return true
        }
        return status.hasSuffix("failed.")
    }

    static func makeNoteSkipStatus(hasRecordingFile: Bool, isBusy: Bool, isRecording: Bool) -> String? {
        guard !isBusy, !isRecording else { return nil }
        return hasRecordingFile ? nil : "Make note could not start."
    }

    static let notesHeaderShowsSpacePopup = true
    static let notesHeaderShowsLanguagePopup = false
    static let notesHeaderShowsModelPopup = false
    static let notesHeaderShowsTemplatePopup = false
    static let notesHeaderShowsReadyLabel = false
    static let notesHeaderShowsCopyMarkdownChip = false
    static let notesHeaderShowsToolbarChip = false
    static let notesHeaderShowsLiveSourceChip = false

    static func notesHeaderShowsTimestampChip(isViewingActiveRecording: Bool) -> Bool {
        isViewingActiveRecording
    }

    static func notesHeaderShowsAutoSavedLabel(hasSavedNotes: Bool) -> Bool {
        hasSavedNotes
    }

    enum TranscriptEngineHeaderState: Equatable {
        case choose
        case inUse
        case finished
    }

    static func transcriptEngineHeaderState(isRecording: Bool, hasFinishedTranscript: Bool) -> TranscriptEngineHeaderState {
        if isRecording {
            return .inUse
        }
        if hasFinishedTranscript {
            return .finished
        }
        return .choose
    }

    static func isPlaceholderTranscript(_ text: String) -> Bool {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            return true
        }
        let placeholders = [
            "Start a recording while the lecture plays.",
            "No transcript saved yet. Click Make note to transcribe this recording.",
            "No transcript available.",
            "Recording in progress. Click the Recording Now banner in the sidebar to return.",
            "Live transcript is turned off in Settings.",
            "Live transcript: listening…",
            "Live transcript: (no speech recognized)",
            "Loading speech model…",
            "Recording. Press Stop recording or Command-Shift-S when the lecture ends.",
        ]
        if placeholders.contains(trimmed) {
            return true
        }
        if trimmed.hasPrefix("Live transcript (") && trimmed.contains("listening") {
            return true
        }
        if trimmed.hasPrefix("Recording. Press Stop recording")
            || trimmed.hasPrefix("Recording Mac system audio")
            || trimmed.hasPrefix("The recorder exited with status") {
            return true
        }
        return false
    }

    static func hasFinishedTranscript(savedTranscript: String, displayedTranscript: String, isRecording: Bool) -> Bool {
        if isRecording {
            return false
        }
        if !savedTranscript.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return true
        }
        return !isPlaceholderTranscript(displayedTranscript)
    }
}
