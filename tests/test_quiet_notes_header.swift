import AppKit
import Foundation

@main
struct QuietNotesHeaderTests {
    private static var passed = 0
    private static var failed = 0

    private static func expect(_ condition: @autoclosure () -> Bool, _ message: String, line: Int = #line) {
        if condition() {
            passed += 1
        } else {
            failed += 1
            fputs("FAIL (line \(line)): \(message)\n", stderr)
        }
    }

    private static func expectEqual<T: Equatable>(_ actual: T, _ expected: T, _ message: String, line: Int = #line) {
        expect(actual == expected, "\(message): expected \(expected), got \(actual)", line: line)
    }

    static func main() {
        expect(!MainWindowLayout.notesHeaderShowsLanguagePopup, "idle notes header hides the language popup")
        expect(!MainWindowLayout.notesHeaderShowsModelPopup, "idle notes header hides the model popup")
        expect(!MainWindowLayout.notesHeaderShowsTemplatePopup, "idle notes header hides the template popup")
        expect(!MainWindowLayout.notesHeaderShowsReadyLabel, "idle notes header hides Ready")
        expect(!MainWindowLayout.notesHeaderShowsCopyMarkdownChip, "idle notes header hides Copy MD")
        expect(!MainWindowLayout.notesHeaderShowsToolbarChip, "idle notes header hides Toolbar")
        expect(!MainWindowLayout.notesHeaderShowsLiveSourceChip, "idle notes header hides Live/Source")
        expect(MainWindowLayout.notesHeaderShowsSpacePopup, "idle notes header keeps the Space chip")
        expect(
            !MainWindowLayout.notesHeaderShowsTimestampChip(isViewingActiveRecording: false),
            "timestamp chip stays hidden when not viewing the active recording"
        )
        expect(
            MainWindowLayout.notesHeaderShowsTimestampChip(isViewingActiveRecording: true),
            "timestamp chip appears while viewing the active recording"
        )
        expect(
            !MainWindowLayout.notesHeaderShowsAutoSavedLabel(hasSavedNotes: false),
            "Auto-saved stays hidden until notes have been saved"
        )
        expect(
            MainWindowLayout.notesHeaderShowsAutoSavedLabel(hasSavedNotes: true),
            "Auto-saved appears after notes save"
        )

        expectEqual(
            MainWindowLayout.transcriptEngineHeaderState(isRecording: false, hasFinishedTranscript: false),
            .choose,
            "pre-transcribe transcript header lets the user choose language and model"
        )
        expectEqual(
            MainWindowLayout.transcriptEngineHeaderState(isRecording: true, hasFinishedTranscript: false),
            .inUse,
            "recording locks language and model"
        )
        expectEqual(
            MainWindowLayout.transcriptEngineHeaderState(isRecording: false, hasFinishedTranscript: true),
            .finished,
            "finished transcript shows the model used and Retranscribe"
        )
        expect(
            MainWindowLayout.isPlaceholderTranscript("Start a recording while the lecture plays."),
            "idle prompt is not a finished transcript"
        )
        expect(
            MainWindowLayout.isPlaceholderTranscript("No transcript saved yet. Click Make note to transcribe this recording."),
            "missing-transcript prompt is not a finished transcript"
        )
        expect(
            !MainWindowLayout.isPlaceholderTranscript("Today we cover Raft consensus."),
            "real transcript text counts as finished transcription"
        )
        expect(
            MainWindowLayout.hasFinishedTranscript(
                savedTranscript: "",
                displayedTranscript: "Start a recording while the lecture plays.",
                isRecording: false
            ) == false,
            "idle lecture without a transcript is not finished"
        )
        expect(
            MainWindowLayout.hasFinishedTranscript(
                savedTranscript: "Saved lecture transcript.",
                displayedTranscript: "Saved lecture transcript.",
                isRecording: false
            ),
            "saved transcript counts as finished"
        )
        expect(
            MainWindowLayout.hasFinishedTranscript(
                savedTranscript: "",
                displayedTranscript: "Live caption from the lecture.",
                isRecording: false
            ),
            "live transcript after stop counts as finished"
        )
        expect(
            !MainWindowLayout.hasFinishedTranscript(
                savedTranscript: "",
                displayedTranscript: "Live caption from the lecture.",
                isRecording: true
            ),
            "in-progress live captions do not count as a finished transcript"
        )

        var lecture = LectureRecord(
            id: "lecture-1",
            title: "Raft",
            spaceID: nil,
            createdAt: Date(timeIntervalSince1970: 0),
            updatedAt: Date(timeIntervalSince1970: 0),
            durationSeconds: 12,
            audioFileName: "lecture-1.m4a",
            notesFileName: nil,
            transcriptFileName: "lecture-1.en.cohere.txt",
            summaryFileName: "lecture-1.md",
            obsidianNotePath: "/tmp/note.md",
            localeIdentifier: "en",
            modelID: "cohere",
            templateID: "default"
        )
        lecture = lecture.applyingRetranscribe(
            localeIdentifier: "zh-HK",
            modelID: "qwen",
            transcriptFileName: "lecture-1.zh-HK.qwen.txt",
            updatedAt: Date(timeIntervalSince1970: 10)
        )
        expectEqual(lecture.localeIdentifier, "zh-HK", "retranscribe stores the new language")
        expectEqual(lecture.modelID, "qwen", "retranscribe stores the new model")
        expectEqual(lecture.transcriptFileName, "lecture-1.zh-HK.qwen.txt", "retranscribe stores the new transcript file")
        expectEqual(lecture.summaryFileName, "lecture-1.md", "retranscribe leaves the existing summary in place")
        expectEqual(lecture.templateID, "default", "retranscribe leaves the existing template in place")

        if failed > 0 {
            fputs("\(failed) failed, \(passed) passed\n", stderr)
            exit(1)
        }
        print("\(passed) passed")
    }
}
