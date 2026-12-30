import AppKit
import Foundation

@main
struct LectureSidebarMultiselectUITests {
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
        if actual == expected {
            passed += 1
        } else {
            failed += 1
            fputs("FAIL (line \(line)): \(message) — expected \(expected), got \(actual)\n", stderr)
        }
    }

    @MainActor
    static func main() {
        let _ = NSApplication.shared

        var clicks: [(String, NSEvent.ModifierFlags)] = []
        var assigned: [([String], String?)] = []
        var trashed: [[String]] = []
        var renamed: [String] = []
        var exported: [String] = []
        var revealed: [String] = []

        let sidebar = SpacesSidebarView(actions: SpacesSidebarActions(
            onSelectFilter: { _ in },
            onSearchChanged: { _ in },
            onNewLecture: {},
            onCreateSpace: {},
            onRenameSpace: { _ in },
            onChangeSpaceColor: { _, _ in },
            onDeleteSpace: { _ in },
            onSelectLecture: { id, modifiers in clicks.append((id, modifiers.intersection(.deviceIndependentFlagsMask))) },
            onSelectLiveLecture: {},
            onAssignLectureToSpace: { _, _ in },
            onAssignLecturesToSpace: { ids, spaceID in assigned.append((ids, spaceID)) },
            onRenameLecture: { renamed.append($0) },
            onRevealLectureAudio: { revealed.append($0) },
            onExportLecture: { exported.append($0) },
            onTrashLecture: { _ in },
            onTrashLectures: { trashed.append($0) },
            onOpenSettings: {}
        ))

        let window = NSWindow(
            contentRect: NSRect(x: -4000, y: -4000, width: SpacesSidebarView.preferredWidth, height: 640),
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

        let lectures = [
            makeLecture(id: "a", title: "Alpha lecture"),
            makeLecture(id: "b", title: "Bravo lecture"),
            makeLecture(id: "c", title: "Charlie lecture"),
            makeLecture(id: "d", title: "Delta lecture"),
        ]
        var selection = LectureSidebarSelection()
        let visibleIDs = lectures.map(\.id)

        func applySelection() {
            sidebar.update(state: SpacesSidebarViewState(
                spaces: [SpaceRecord(id: "s1", name: "CS 229", color: .blue, createdAt: Date())],
                spaceCounts: ["s1": 0],
                allLecturesCount: lectures.count,
                activeFilter: .all,
                searchQuery: "",
                groupedLectures: [(group: .earlier, lectures: lectures)],
                selectedLectureID: selection.primaryID,
                selectedLectureIDs: selection.selectedIDs,
                liveBanner: nil
            ))
            contentView.layoutSubtreeIfNeeded()
        }

        applySelection()

        guard let alpha = lectureRow(titled: "Alpha lecture", in: sidebar),
              lectureRow(titled: "Bravo lecture", in: sidebar) != nil,
              let charlie = lectureRow(titled: "Charlie lecture", in: sidebar),
              lectureRow(titled: "Delta lecture", in: sidebar) != nil else {
            fputs("FAIL: missing lecture rows\n", stderr)
            exit(1)
        }

        click(alpha, in: window, modifiers: [])
        expectEqual(clicks.last?.0, "a", "plain click reports the clicked lecture")
        expectEqual(clicks.last?.1.contains(.command) ?? true, false, "plain click has no command modifier")
        selection.click("a", modifiers: [], visibleIDs: visibleIDs)
        applySelection()
        expect(isSelectedTitle("Alpha lecture", in: sidebar), "plain click highlights the clicked lecture")
        expect(!isSelectedTitle("Bravo lecture", in: sidebar), "plain click leaves other lectures unselected")

        clicks.removeAll()
        click(charlie, in: window, modifiers: [.command])
        expectEqual(clicks.last?.0, "c", "command-click reports the clicked lecture")
        expect(clicks.last?.1.contains(.command) == true, "command-click forwards the command modifier")
        selection.click("c", modifiers: [.command], visibleIDs: visibleIDs)
        applySelection()
        expect(isSelectedTitle("Alpha lecture", in: sidebar), "command-click keeps the previous lecture highlighted")
        expect(isSelectedTitle("Charlie lecture", in: sidebar), "command-click highlights the added lecture")
        expect(!isSelectedTitle("Bravo lecture", in: sidebar), "command-click does not select lectures outside the set")

        clicks.removeAll()
        click(alpha, in: window, modifiers: [])
        selection.click("a", modifiers: [], visibleIDs: visibleIDs)
        applySelection()
        click(charlie, in: window, modifiers: [.shift])
        expect(clicks.last?.1.contains(.shift) == true, "shift-click forwards the shift modifier")
        selection.click("c", modifiers: [.shift], visibleIDs: visibleIDs)
        applySelection()
        expect(isSelectedTitle("Alpha lecture", in: sidebar), "shift-click highlights the range start")
        expect(isSelectedTitle("Bravo lecture", in: sidebar), "shift-click highlights the range middle")
        expect(isSelectedTitle("Charlie lecture", in: sidebar), "shift-click highlights the range end")
        expect(!isSelectedTitle("Delta lecture", in: sidebar), "shift-click leaves lectures outside the range unselected")

        guard let selectedCharlie = lectureRow(titled: "Charlie lecture", in: sidebar),
              let unselectedDelta = lectureRow(titled: "Delta lecture", in: sidebar) else {
            fputs("FAIL: lecture rows disappeared after selection rebuild\n", stderr)
            exit(1)
        }

        let selectedMenu = selectedCharlie.menu(for: rightClickEvent(on: selectedCharlie, in: window))
        expect(selectedMenu?.items.contains(where: { $0.title == "Move 3 Lectures to Trash…" }) == true,
               "right-clicking a selected lecture offers bulk trash")
        expect(selectedMenu?.items.contains(where: { $0.title == "Rename…" }) == true,
               "bulk context menu still includes Rename")
        expect(selectedMenu?.items.contains(where: { $0.title == "Reveal Audio in Finder" }) == true,
               "bulk context menu still includes Reveal Audio")
        expect(selectedMenu?.items.contains(where: { $0.title == "Export as PDF / Word…" }) == true,
               "bulk context menu still includes Export")

        if let trashItem = selectedMenu?.items.first(where: { $0.title == "Move 3 Lectures to Trash…" }) {
            _ = selectedCharlie.perform(trashItem.action, with: trashItem)
            expectEqual(trashed.last ?? [], ["a", "b", "c"], "bulk trash uses the visible selected lecture ids")
        } else {
            expect(false, "bulk trash menu item is invokable")
        }

        if let moveItem = selectedMenu?.items.first(where: { $0.title == "Move to Space" }),
           let uncategorized = moveItem.submenu?.items.first(where: { $0.title == "Uncategorized" }) {
            _ = selectedCharlie.perform(uncategorized.action, with: uncategorized)
            expectEqual(assigned.last?.0 ?? [], ["a", "b", "c"], "bulk move uses the visible selected lecture ids")
        } else {
            expect(false, "Move to Space submenu is available on a multi-selection")
        }

        if let renameItem = selectedMenu?.items.first(where: { $0.title == "Rename…" }) {
            _ = selectedCharlie.perform(renameItem.action, with: renameItem)
            expectEqual(renamed.last, "c", "Rename stays on the right-clicked lecture")
        }
        if let exportItem = selectedMenu?.items.first(where: { $0.title == "Export as PDF / Word…" }) {
            _ = selectedCharlie.perform(exportItem.action, with: exportItem)
            expectEqual(exported.last, "c", "Export stays on the right-clicked lecture")
        }
        if let revealItem = selectedMenu?.items.first(where: { $0.title == "Reveal Audio in Finder" }) {
            _ = selectedCharlie.perform(revealItem.action, with: revealItem)
            expectEqual(revealed.last, "c", "Reveal Audio stays on the right-clicked lecture")
        }

        clicks.removeAll()
        let unselectedMenu = unselectedDelta.menu(for: rightClickEvent(on: unselectedDelta, in: window))
        expectEqual(clicks.last?.0, "d", "right-clicking an unselected lecture selects it first")
        expectEqual(clicks.last?.1 ?? [.command], [], "right-click exclusive select uses no modifiers")
        expect(unselectedMenu?.items.contains(where: { $0.title == "Move to Trash…" }) == true,
               "right-clicking an unselected lecture uses the single-lecture trash title")

        // Regression test: when onSelectLecture synchronously calls sidebar.update(state:) (as in LectureNotesApp),
        // the right-clicked row must NOT be deallocated before its NSMenu items are invoked.
        var syncSidebar: SpacesSidebarView?
        var syncRenamed: [String] = []
        let liveBehaviorSidebar = SpacesSidebarView(actions: SpacesSidebarActions(
            onSelectFilter: { _ in },
            onSearchChanged: { _ in },
            onNewLecture: {},
            onCreateSpace: {},
            onRenameSpace: { _ in },
            onChangeSpaceColor: { _, _ in },
            onDeleteSpace: { _ in },
            onSelectLecture: { id, _ in
                syncSidebar?.update(state: SpacesSidebarViewState(
                    spaces: [],
                    spaceCounts: [:],
                    allLecturesCount: lectures.count,
                    activeFilter: .all,
                    searchQuery: "",
                    groupedLectures: [(group: .earlier, lectures: lectures)],
                    selectedLectureID: id,
                    selectedLectureIDs: [id],
                    liveBanner: nil
                ))
            },
            onSelectLiveLecture: {},
            onAssignLectureToSpace: { _, _ in },
            onRenameLecture: { syncRenamed.append($0) },
            onRevealLectureAudio: { _ in },
            onTrashLecture: { _ in },
            onOpenSettings: {}
        ))
        syncSidebar = liveBehaviorSidebar
        let liveWindow = NSWindow(
            contentRect: NSRect(x: -4000, y: -4000, width: SpacesSidebarView.preferredWidth, height: 640),
            styleMask: [.titled],
            backing: .buffered,
            defer: false
        )
        liveWindow.contentView?.addSubview(liveBehaviorSidebar)
        weak var weakBravoRow: NSView?
        let menu: NSMenu? = autoreleasepool {
            liveBehaviorSidebar.update(state: SpacesSidebarViewState(
                spaces: [],
                spaceCounts: [:],
                allLecturesCount: lectures.count,
                activeFilter: .all,
                searchQuery: "",
                groupedLectures: [(group: .earlier, lectures: lectures)],
                selectedLectureID: "a",
                selectedLectureIDs: ["a"],
                liveBanner: nil
            ))
            liveWindow.contentView?.layoutSubtreeIfNeeded()
            guard let bravoRow = lectureRow(titled: "Bravo lecture", in: liveBehaviorSidebar) else {
                return nil
            }
            weakBravoRow = bravoRow
            return bravoRow.menu(for: rightClickEvent(on: bravoRow, in: liveWindow))
        }
        expect(weakBravoRow != nil, "right-clicked lecture row stays alive after synchronous update(state:) so context menu remains valid")
        if let menu {
            // Real AppKit dispatches menuDidClose(_:) BEFORE the clicked NSMenuItem.action runs.
            menu.delegate?.menuDidClose?(menu)
            autoreleasepool {
                if let renameItem = menu.items.first(where: { $0.title == "Rename…" }),
                   let target = renameItem.target,
                   let action = renameItem.action {
                    _ = (target as AnyObject).perform(action, with: renameItem)
                }
            }
            expectEqual(syncRenamed, ["b"], "context menu action stays alive after menuDidClose when right-clicking an unselected lecture triggered update(state:)")
            RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.02))
            expect(weakBravoRow != nil, "in-place selection update keeps visible row mounted after menu closes")
            autoreleasepool {
                liveBehaviorSidebar.update(state: SpacesSidebarViewState(
                    spaces: [],
                    spaceCounts: [:],
                    allLecturesCount: 1,
                    activeFilter: .all,
                    searchQuery: "Alpha",
                    groupedLectures: [(group: .earlier, lectures: [lectures[0]])],
                    selectedLectureID: "a",
                    selectedLectureIDs: ["a"],
                    liveBanner: nil
                ))
            }
            RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.02))
            expect(weakBravoRow == nil, "deferred menu cleanup does not retain row once removed from visible list")
        } else {
            expect(false, "Bravo lecture row exists for context menu test")
        }

        // Even when groupedLectures rebuilds completely while a context menu is open, retainedMenuOwner keeps target alive across menuDidClose until action fires
        syncRenamed.removeAll()
        weak var rebuiltRowWeak: NSView?
        let rebuiltMenu: NSMenu? = autoreleasepool {
            guard let alphaRow = lectureRow(titled: "Alpha lecture", in: liveBehaviorSidebar) else { return nil }
            rebuiltRowWeak = alphaRow
            let m = alphaRow.menu(for: rightClickEvent(on: alphaRow, in: liveWindow))
            liveBehaviorSidebar.update(state: SpacesSidebarViewState(
                spaces: [],
                spaceCounts: [:],
                allLecturesCount: 1,
                activeFilter: .all,
                searchQuery: "Delta",
                groupedLectures: [(group: .earlier, lectures: [lectures[3]])],
                selectedLectureID: "d",
                selectedLectureIDs: ["d"],
                liveBanner: nil
            ))
            return m
        }
        expect(rebuiltRowWeak != nil, "open context menu row stays retained across full list rebuild until menu closes")
        if let rebuiltMenu {
            rebuiltMenu.delegate?.menuDidClose?(rebuiltMenu)
            autoreleasepool {
                if let renameItem = rebuiltMenu.items.first(where: { $0.title == "Rename…" }),
                   let target = renameItem.target,
                   let action = renameItem.action {
                    _ = (target as AnyObject).perform(action, with: renameItem)
                }
            }
            expectEqual(syncRenamed, ["a"], "open context menu action still fires after menuDidClose + full list rebuild")
            RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.02))
            expect(rebuiltRowWeak == nil, "deferred menu cleanup releases rebuilt row after action dispatch")
        }

        // Huge durationSeconds (1e20) must not crash sidebarFormatDuration
        let hugeLecture = LectureRecord(
            id: "huge",
            title: "Huge Duration",
            spaceID: nil,
            createdAt: Date(),
            updatedAt: Date(),
            durationSeconds: 1e20,
            audioFileName: nil,
            notesFileName: nil,
            transcriptFileName: nil,
            summaryFileName: nil,
            obsidianNotePath: nil,
            localeIdentifier: nil,
            modelID: nil,
            templateID: nil
        )
        liveBehaviorSidebar.update(state: SpacesSidebarViewState(
            spaces: [],
            spaceCounts: [:],
            allLecturesCount: 1,
            activeFilter: .all,
            searchQuery: "",
            groupedLectures: [(group: .earlier, lectures: [hugeLecture])],
            selectedLectureID: "huge",
            selectedLectureIDs: ["huge"],
            liveBanner: nil
        ))
        expect(lectureRow(titled: "Huge Duration", in: liveBehaviorSidebar) != nil, "sidebar handles extreme 1e20 duration without trapping")

        if failed > 0 {
            fputs("FAILED: \(failed) failed, \(passed) passed\n", stderr)
            exit(1)
        }
        print("OK: all \(passed) assertions passed")
    }

    private static func makeLecture(id: String, title: String) -> LectureRecord {
        LectureRecord(
            id: id,
            title: title,
            spaceID: nil,
            createdAt: Date(),
            updatedAt: Date(),
            durationSeconds: 12,
            audioFileName: "\(id).m4a",
            notesFileName: nil,
            transcriptFileName: nil,
            summaryFileName: "\(id).md",
            obsidianNotePath: nil,
            localeIdentifier: nil,
            modelID: nil,
            templateID: nil
        )
    }

    @MainActor
    private static func click(_ row: NSView, in window: NSWindow, modifiers: NSEvent.ModifierFlags) {
        let location = row.convert(NSPoint(x: row.bounds.midX, y: row.bounds.midY), to: nil)
        let timestamp = ProcessInfo.processInfo.systemUptime
        guard let down = NSEvent.mouseEvent(
            with: .leftMouseDown,
            location: location,
            modifierFlags: modifiers,
            timestamp: timestamp,
            windowNumber: window.windowNumber,
            context: nil,
            eventNumber: 1,
            clickCount: 1,
            pressure: 1
        ), let up = NSEvent.mouseEvent(
            with: .leftMouseUp,
            location: location,
            modifierFlags: modifiers,
            timestamp: timestamp + 0.01,
            windowNumber: window.windowNumber,
            context: nil,
            eventNumber: 2,
            clickCount: 1,
            pressure: 0
        ) else {
            fputs("FAIL: could not create mouse events\n", stderr)
            exit(1)
        }
        row.mouseDown(with: down)
        row.mouseUp(with: up)
    }

    @MainActor
    private static func rightClickEvent(on row: NSView, in window: NSWindow) -> NSEvent {
        let location = row.convert(NSPoint(x: row.bounds.midX, y: row.bounds.midY), to: nil)
        guard let event = NSEvent.mouseEvent(
            with: .rightMouseDown,
            location: location,
            modifierFlags: [],
            timestamp: ProcessInfo.processInfo.systemUptime,
            windowNumber: window.windowNumber,
            context: nil,
            eventNumber: 3,
            clickCount: 1,
            pressure: 1
        ) else {
            fputs("FAIL: could not create right-click event\n", stderr)
            exit(1)
        }
        return event
    }

    @MainActor
    private static func lectureRow(titled title: String, in view: NSView) -> NSView? {
        guard let label = findLabel(in: view, containing: title) else { return nil }
        var current: NSView? = label
        while let node = current {
            if node.bounds.height >= 36, node.superview is NSStackView {
                return node
            }
            current = node.superview
        }
        return label.superview?.superview
    }

    @MainActor
    private static func isSelectedTitle(_ title: String, in view: NSView) -> Bool {
        guard let label = findLabel(in: view, containing: title) else { return false }
        return label.font?.fontDescriptor.symbolicTraits.contains(.bold) == true
            || (label.font?.fontName.lowercased().contains("semibold") ?? false)
            || NSFont.systemFont(ofSize: 12.5, weight: .semibold).fontName == label.font?.fontName
    }

    private static func findLabel(in view: NSView, containing text: String) -> NSTextField? {
        if let label = view as? NSTextField, label.stringValue == text {
            return label
        }
        for sub in view.subviews {
            if let found = findLabel(in: sub, containing: text) { return found }
        }
        return nil
    }
}
