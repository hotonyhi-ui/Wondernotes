import AppKit
import Foundation

@main
struct SpacesSidebarSettingsTests {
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

        var settingsOpenCount = 0
        let sidebar = SpacesSidebarView(actions: SpacesSidebarActions(
            onSelectFilter: { _ in },
            onSearchChanged: { _ in },
            onNewLecture: {},
            onCreateSpace: {},
            onRenameSpace: { _ in },
            onChangeSpaceColor: { _, _ in },
            onDeleteSpace: { _ in },
            onSelectLecture: { _, _ in },
            onSelectLiveLecture: {},
            onAssignLectureToSpace: { _, _ in },
            onRenameLecture: { _ in },
            onRevealLectureAudio: { _ in },
            onTrashLecture: { _ in },
            onOpenSettings: { settingsOpenCount += 1 }
        ))

        let window = NSWindow(
            contentRect: NSRect(x: -4000, y: -4000, width: SpacesSidebarView.preferredWidth, height: 600),
            styleMask: [.titled],
            backing: .buffered,
            defer: false
        )
        window.contentView?.addSubview(sidebar)
        guard let contentView = window.contentView else {
            fputs("FAIL: missing contentView\n", stderr)
            exit(1)
        }
        NSLayoutConstraint.activate([
            sidebar.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            sidebar.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
            sidebar.topAnchor.constraint(equalTo: contentView.topAnchor),
            sidebar.bottomAnchor.constraint(equalTo: contentView.bottomAnchor),
        ])

        sidebar.update(state: SpacesSidebarViewState(
            spaces: [SpaceRecord(id: "s1", name: "CS 229", color: .blue, createdAt: Date())],
            spaceCounts: ["s1": 1],
            allLecturesCount: 1,
            activeFilter: .all,
            searchQuery: "",
            groupedLectures: [],
            selectedLectureID: nil,
            selectedLectureIDs: [],
            liveBanner: nil
        ))
        contentView.layoutSubtreeIfNeeded()

        // 1. Verify scrollView sits strictly above the pinned Settings footer control with no overlap.
        let scrollView = sidebar.subviews.compactMap { $0 as? NSScrollView }.first
        let settingsControl = sidebar.subviews.compactMap { $0 as? NSControl }.first {
            $0.accessibilityLabel() == "Settings"
        }
        expect(scrollView != nil, "sidebar contains NSScrollView")
        expect(settingsControl != nil, "sidebar contains Settings footer control")
        if let scrollView, let settingsControl {
            expect(settingsControl.frame.height == 32, "Settings footer row height is 32pt (got \(settingsControl.frame.height))")
            expect(settingsControl.frame.width > 180, "Settings footer spans sidebar width (got \(settingsControl.frame.width))")
            expect(scrollView.frame.minY >= settingsControl.frame.maxY, "scrollView does not overlap Settings footer (scroll minY=\(scrollView.frame.minY), footer maxY=\(settingsControl.frame.maxY))")
        }

        // 2. Verify clicking the Settings footer triggers onOpenSettings exactly once.
        sidebar.clickSettingsFooterForTesting()
        expect(settingsOpenCount == 1, "clickSettingsFooterForTesting triggered onOpenSettings once (got \(settingsOpenCount))")

        // 3. Search and New Lecture no longer occupy a sidebar row.
        expect(findSearchField(in: sidebar) == nil, "sidebar no longer contains a Search notes field")
        expect(findButton(in: sidebar, accessibilityLabel: "New Lecture") == nil, "sidebar no longer contains the New Lecture button")
        let spacesHeader = findLabel(in: sidebar, containing: "SPACES")
        expect(spacesHeader != nil, "sidebar still shows the SPACES header")
        if let spacesHeader {
            let headerFrame = spacesHeader.convert(spacesHeader.bounds, to: sidebar)
            let distanceFromTop = sidebar.bounds.height - headerFrame.maxY
            expect(distanceFromTop <= 20, "SPACES header starts near the top of the sidebar (distanceFromTop=\(distanceFromTop))")
        }

        // 4. Verify dark/light appearance transitions run cleanly.
        sidebar.appearance = NSAppearance(named: .darkAqua)
        sidebar.viewDidChangeEffectiveAppearance()
        sidebar.appearance = NSAppearance(named: .aqua)
        sidebar.viewDidChangeEffectiveAppearance()
        expect(true, "appearance refresh completed cleanly in darkAqua and aqua")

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

    private static func findButton(in view: NSView, accessibilityLabel: String) -> NSButton? {
        if let button = view as? NSButton, button.accessibilityLabel() == accessibilityLabel {
            return button
        }
        for sub in view.subviews {
            if let found = findButton(in: sub, accessibilityLabel: accessibilityLabel) { return found }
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
}
