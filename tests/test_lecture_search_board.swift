import AppKit
import Foundation

@main
struct LectureSearchBoardTests {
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

    @MainActor
    static func main() {
        let _ = NSApplication.shared

        var queryChanges: [String] = []
        var selectedIDs: [String] = []
        var dismissCount = 0

        let board = LectureSearchBoardView()
        board.onQueryChanged = { queryChanges.append($0) }
        board.onSelectLecture = { selectedIDs.append($0) }
        board.onDismiss = { dismissCount += 1 }

        let window = NSWindow(
            contentRect: NSRect(x: -4000, y: -4000, width: 928, height: 740),
            styleMask: [.titled],
            backing: .buffered,
            defer: false
        )
        guard let contentView = window.contentView else {
            fputs("FAIL: missing contentView\n", stderr)
            exit(1)
        }
        board.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(board)
        NSLayoutConstraint.activate([
            board.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            board.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
            board.topAnchor.constraint(equalTo: contentView.topAnchor),
            board.bottomAnchor.constraint(equalTo: contentView.bottomAnchor),
        ])

        expect(!board.isPresented, "search board starts hidden")

        let lecture = LectureRecord(
            id: "lec-1",
            title: "Organic Chemistry",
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
        let emptyHit = LectureSearchHit(lecture: lecture, source: nil, snippet: "", matchCount: 0)
        board.present(query: "", results: [emptyHit])
        contentView.layoutSubtreeIfNeeded()

        expect(board.isPresented, "present() shows the search board")
        let searchField = findSearchField(in: board)
        expect(searchField != nil, "search board contains a search field")
        expect(searchField?.placeholderString == "Search notes…", "search board placeholder is Search notes…")
        expect(findLabel(in: board, containing: "Organic Chemistry") != nil, "empty query lists recent lectures")

        searchField?.stringValue = "organic"
        board.controlTextDidChange(Notification(name: NSControl.textDidChangeNotification, object: searchField))
        expect(queryChanges.last == "organic", "typing in the board reports the query")

        let notesHit = LectureSearchHit(
            lecture: lecture,
            source: .notes,
            snippet: "Notes  ·  The lab notes mention organic reaction mechanisms.",
            matchCount: 1
        )
        board.update(query: "organic", results: [notesHit])
        contentView.layoutSubtreeIfNeeded()
        expect(findLabel(in: board, containing: "Organic Chemistry") != nil, "matching lecture stays visible")
        expect(findLabel(in: board, containing: "Notes") != nil, "notes match shows a Notes label")
        expect(findLabel(in: board, containing: "reaction mechanisms") != nil, "notes match shows the surrounding snippet")
        expect(findLabel(in: board, containing: "NOTES MATCHES") != nil, "notes matches use a NOTES MATCHES heading")
        expect(labelHighlightsQuery(in: board, query: "organic"), "notes snippet highlights the matched query")

        board.selectFirstResultForTesting()
        expect(selectedIDs == ["lec-1"], "choosing a result reports the lecture id")

        board.dismiss()
        expect(!board.isPresented, "dismiss() hides the search board")
        expect(dismissCount == 1, "dismiss reports once")

        if failed > 0 {
            fputs("FAILED: \(failed) failed, \(passed) passed\n", stderr)
            exit(1)
        }
        print("OK: all \(passed) assertions passed")
    }

    private static func findSearchField(in view: NSView) -> NSSearchField? {
        if let field = view as? NSSearchField { return field }
        for sub in view.subviews {
            if let found = findSearchField(in: sub) { return found }
        }
        return nil
    }

    private static func findLabel(in view: NSView, containing text: String) -> NSTextField? {
        if let label = view as? NSTextField, label.stringValue.contains(text) {
            return label
        }
        for sub in view.subviews {
            if let found = findLabel(in: sub, containing: text) { return found }
        }
        return nil
    }

    private static func labelHighlightsQuery(in view: NSView, query: String) -> Bool {
        if let label = view as? NSTextField {
            let text = label.attributedStringValue.string
            let range = (text as NSString).range(of: query, options: .caseInsensitive)
            if range.location != NSNotFound {
                var highlighted = false
                label.attributedStringValue.enumerateAttribute(.foregroundColor, in: range, options: []) { value, _, stop in
                    if let color = value as? NSColor, color != .secondaryLabelColor, color != .labelColor {
                        highlighted = true
                        stop.pointee = true
                    }
                }
                if highlighted { return true }
            }
        }
        for sub in view.subviews {
            if labelHighlightsQuery(in: sub, query: query) { return true }
        }
        return false
    }
}
