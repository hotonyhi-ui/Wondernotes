import AppKit
import Foundation

@main
enum SettingsSearchTests {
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
        expect(SettingsSearchIndex.matches(query: "folder", fields: ["Notes Folder", "Folder"]), "folder matches Notes Folder")
        expect(!SettingsSearchIndex.matches(query: "folder", fields: ["Appearance"]), "folder does not match Appearance")
        expect(SettingsSearchIndex.matches(query: "API key", fields: ["OpenAI API Key", "cloud"]), "multi-token query matches")
        expect(SettingsSearchIndex.results(for: "   ").isEmpty, "blank query returns no results")

        let folderHits = SettingsSearchIndex.results(for: "folder")
        expect(folderHits.contains(where: { $0.title == "Notes Folder" }), "catalog finds Notes Folder")
        expect(folderHits.allSatisfy { $0.section == .notesStorage || $0.matches("folder") }, "folder hits stay relevant")
        expect(SettingsSearchIndex.results(for: "vault").contains(where: { $0.title == "Obsidian vault" }), "vault keyword finds Obsidian vault")
        expect(SettingsSearchIndex.results(for: "google drive").contains(where: { $0.title == "Notes Folder" }), "catalog finds Google Drive through Notes Folder")

        let hotkeyHits = SettingsSearchIndex.results(for: "hotkey")
        expect(hotkeyHits.contains(where: { $0.section == .shortcuts }), "hotkey finds Shortcuts")

        let nonsense = SettingsSearchIndex.results(for: "zzzz-no-such-setting")
        expect(nonsense.isEmpty, "unknown query returns no catalog hits")

        let suite = "lecturenotes.settings.search.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        let settings = AppSettings(defaults: defaults)
        let actions = SettingsActions(
            onAppearanceChanged: { _ in },
            onFloatingPillDefaultChanged: { _ in },
            onLanguageChanged: { _ in },
            onModelChangedForLanguage: { _, _ in },
            onPinnedLanguagesChanged: { _ in },
            onStartModelDownload: { _ in },
            onCancelModelDownload: { _ in },
            onDeleteModel: { _ in },
            onAddCustomModel: { _ in },
            onSaveCloudKey: { _, _ in true },
            onDeleteCloudKey: { _ in },
            onTestCloudProvider: { _, _, _, _, done in done(false, "") },
            onTemplateChanged: { _ in },
            onEditingToolbarPreferencesChanged: { _ in },
            onOpenTemplatesFolder: {},
            onVaultPathChanged: { _ in },
            onRecordingsChanged: {},
            onHotKeysChanged: {},
            onStopServers: {},
            onStopOnQuitChanged: { _ in },
            onSettingsChanged: {},
            activeRecordingURLProvider: { nil }
        )
        let controller = SettingsWindowController(settings: settings, actions: actions)
        controller.show()
        guard let root = controller.window?.contentView else {
            fputs("FAIL: settings window missing content view\n", stderr)
            exit(1)
        }
        root.layoutSubtreeIfNeeded()

        let searchField = findSearchField(in: root)
        expect(searchField != nil, "settings window contains a search field")
        expect(searchField?.placeholderString == "Search settings", "search field placeholder is Search settings")

        let widthBeforeSearch = controller.window?.frame.width ?? 0
        searchField?.stringValue = "folder"
        controller.controlTextDidChange(Notification(name: NSControl.textDidChangeNotification, object: searchField))
        expect(controller.isSearchActive, "typing folder activates search")
        expect(headerTitle(in: root) == "Search", "search mode updates the detail header")
        expect(resultTitles(in: root).contains(where: { $0.contains("Notes Folder") }), "search results include Notes Folder")
        expect(abs((controller.window?.frame.width ?? 0) - widthBeforeSearch) < 1, "settings search does not widen the window")

        searchField?.stringValue = "gemini"
        controller.controlTextDidChange(Notification(name: NSControl.textDidChangeNotification, object: searchField))
        expect(controller.isSearchActive, "typing gemini activates search")
        expect(abs((controller.window?.frame.width ?? 0) - widthBeforeSearch) < 1, "gemini search does not widen the window")

        searchField?.stringValue = ""
        controller.controlTextDidChange(Notification(name: NSControl.textDidChangeNotification, object: searchField))
        expect(!controller.isSearchActive, "clearing the field leaves search")
        expect(headerTitle(in: root) == "General", "clearing search restores the current section")
        expect(abs((controller.window?.frame.width ?? 0) - widthBeforeSearch) < 1, "clearing search restores the previous window width")

        controller.selectSection(.notesStorage)
        root.layoutSubtreeIfNeeded()
        let notesButtons = allButtons(in: root).map { button -> String in
            let title = button.attributedTitle.string
            return title.isEmpty ? button.title : title
        }
        expect(!notesButtons.contains("Documents"), "Documents is not listed as a cloud desktop folder")
        expect(notesButtons.contains("Reset"), "Reset still restores the Documents notes folder")
        for folder in NotesDestination.detectedCloudFolders() {
            expect(
                notesButtons.contains(folder.provider.displayName),
                "cloud desktop folders still include \(folder.provider.displayName)"
            )
        }

        defaults.removePersistentDomain(forName: suite)
        controller.window?.orderOut(nil)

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

    private static func headerTitle(in view: NSView) -> String? {
        let labels = allLabels(in: view)
        return labels.first(where: { $0.font?.pointSize == 20 })?.stringValue
    }

    private static func resultTitles(in view: NSView) -> [String] {
        allButtons(in: view).compactMap { button in
            let title = button.attributedTitle.string
            return title.isEmpty ? nil : title
        }
    }

    private static func allLabels(in view: NSView) -> [NSTextField] {
        var out: [NSTextField] = []
        if let label = view as? NSTextField { out.append(label) }
        for sub in view.subviews { out.append(contentsOf: allLabels(in: sub)) }
        return out
    }

    private static func allButtons(in view: NSView) -> [NSButton] {
        var out: [NSButton] = []
        if let button = view as? NSButton { out.append(button) }
        for sub in view.subviews { out.append(contentsOf: allButtons(in: sub)) }
        return out
    }
}
