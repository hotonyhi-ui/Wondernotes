import AppKit
import Foundation

@main
struct LectureSearchMatchTests {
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

    static func main() {
        let lecture = LectureRecord(
            id: "lec-raft",
            title: "Week 5: Distributed Consensus & Raft",
            spaceID: nil,
            createdAt: Date(),
            updatedAt: Date(),
            durationSeconds: 12,
            audioFileName: nil,
            notesFileName: nil,
            transcriptFileName: nil,
            summaryFileName: nil,
            obsidianNotePath: nil,
            localeIdentifier: nil,
            modelID: nil,
            templateID: nil
        )

        let notes = "Raft splits consensus into leader election, log replication, and safety guarantees."
        let summary = "Leader Election & Terms: Followers start randomized election timeouts."
        let transcript = "The lecturer later mentions leader election again during Q&A."

        let notesHit = LectureSearchMatch.hit(
            for: lecture,
            query: "leader election",
            notes: notes,
            summary: summary,
            transcript: transcript
        )
        expect(notesHit.source == .notes, "notes content is preferred when it contains the query")
        expect(notesHit.snippet.localizedCaseInsensitiveContains("leader election"), "notes snippet includes the matched phrase")
        expect(notesHit.snippet.hasPrefix("Notes"), "notes snippet is labeled Notes")
        expect(notesHit.matchCount == 1, "notes match count is the number of notes occurrences")

        let summaryHit = LectureSearchMatch.hit(
            for: lecture,
            query: "randomized election",
            notes: notes,
            summary: summary,
            transcript: transcript
        )
        expect(summaryHit.source == .summary, "summary is used when notes do not contain the query")
        expect(summaryHit.snippet.hasPrefix("Summary"), "summary snippet is labeled Summary")
        expect(summaryHit.matchCount == 1, "summary match count is counted in the summary")

        let transcriptHit = LectureSearchMatch.hit(
            for: lecture,
            query: "Q&A",
            notes: notes,
            summary: summary,
            transcript: transcript
        )
        expect(transcriptHit.source == .transcript, "transcript is used when notes and summary miss")
        expect(transcriptHit.snippet.hasPrefix("Transcript"), "transcript snippet is labeled Transcript")

        let titleHit = LectureSearchMatch.hit(
            for: lecture,
            query: "Week 5",
            notes: notes,
            summary: summary,
            transcript: transcript
        )
        expect(titleHit.source == .title, "title-only matches stay labeled as title")
        expect(titleHit.snippet.isEmpty, "title-only matches do not invent a body snippet")

        let snippet = LectureSearchMatch.snippet(
            aroundFirstMatchOf: "leader election",
            in: String(repeating: "padding ", count: 20) + "leader election happens here " + String(repeating: "tail ", count: 20)
        )
        expect(snippet.contains("leader election"), "long text snippet still contains the match")
        expect(snippet.hasPrefix("…") || snippet.hasSuffix("…"), "long text snippet is truncated around the match")

        let ranges = LectureSearchMatch.ranges(of: "Leader Election", in: "leader election and Leader Election")
        expect(ranges.count == 2, "match ranges are case-insensitive")

        let multiSpaceAttr = LectureSearchMatch.attributedSnippet(
            "Notes  ·  leader election happens here",
            query: "leader   election",
            baseColor: .secondaryLabelColor,
            font: .systemFont(ofSize: 12)
        )
        var foundHighlight = false
        multiSpaceAttr.enumerateAttribute(.foregroundColor, in: NSRange(location: 0, length: multiSpaceAttr.length), options: []) { val, range, _ in
            if let color = val as? NSColor, color == LectureSearchMatch.highlightForeground, range.length > 0 {
                foundHighlight = true
            }
        }
        expect(foundHighlight, "attributedSnippet highlights query even with extra internal whitespace")

        let textView = NSTextView(frame: NSRect(x: 0, y: 0, width: 320, height: 120))
        textView.string = notes + " " + summary
        let highlighted = LectureSearchMatch.highlight(query: "leader election", in: textView)
        expect(highlighted == 2, "highlighter marks every notes occurrence")
        expect(
            textView.layoutManager?.temporaryAttribute(.backgroundColor, atCharacterIndex: 28, effectiveRange: nil) != nil,
            "matched notes text receives a highlight background"
        )
        LectureSearchMatch.clearHighlights(in: textView)
        expect(
            textView.layoutManager?.temporaryAttribute(.backgroundColor, atCharacterIndex: 28, effectiveRange: nil) == nil,
            "clearing highlights removes the match background"
        )

        if failed > 0 {
            fputs("FAILED: \(failed) failed, \(passed) passed\n", stderr)
            exit(1)
        }
        print("OK: all \(passed) assertions passed")
    }
}
