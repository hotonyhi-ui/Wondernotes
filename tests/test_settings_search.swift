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

        // Regression tests for SettingsWindowController bugs (M5B)
        runSettingsRegressionTests()

        if failed > 0 {
            fputs("FAILED: \(failed) failed, \(passed) passed\n", stderr)
            exit(1)
        }
        print("OK: all \(passed) assertions passed")
    }

    @MainActor
    private static func runSettingsRegressionTests() {
        let suite = "lecturenotes.settings.regressions.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        defer { defaults.removePersistentDomain(forName: suite) }

        let settings = AppSettings(defaults: defaults)
        settings.defaultLocaleIdentifier = "zh_TW" // Apple Speech (native streaming)
        settings.liveTranscriptEnabled = true

        var capturedCloudCompletions: [(Bool, String) -> Void] = []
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
            onTestCloudProvider: { _, _, _, _, done in
                capturedCloudCompletions.append(done)
            },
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
        controller.show(section: .recording)
        guard let root = controller.window?.contentView else {
            expect(false, "regression controller has contentView")
            return
        }
        defer { controller.window?.orderOut(nil) }

        // 1. Chunk interval popup should respect chunkIntervalControlEnabled() on initial build
        let chunkPopup = allPopUps(in: root).first { popup in
            popup.itemTitles.contains("6s") && popup.itemTitles.contains("10s")
        }
        expect(chunkPopup != nil, "recording section has chunk interval popup")
        expect(
            chunkPopup?.isEnabled == false,
            "chunk interval popup is disabled initially when native streaming Apple Speech is active"
        )

        // 2. Empty search hint should wrap instead of truncating on a single line
        let searchField = findSearchField(in: root)
        searchField?.stringValue = "zzzz-no-such-setting-xyz"
        controller.controlTextDidChange(Notification(name: NSControl.textDidChangeNotification, object: searchField))
        let emptyHintLabel = allLabels(in: root).first { $0.stringValue.contains("Try a setting name") }
        expect(emptyHintLabel != nil, "empty search shows hint label")
        expect(
            emptyHintLabel?.lineBreakMode == .byWordWrapping && emptyHintLabel?.maximumNumberOfLines == 0,
            "empty search hint label wraps across lines"
        )

        // 3. Cloud test in-flight state survives update(state:) and section switches, and ignores stale completions
        let emptyState = SettingsViewState(
            languages: [SettingsLanguageChoice(title: "Mandarin (Traditional)", localeIdentifier: "zh_TW")],
            allLanguages: ASRModelCatalog.shared.languages,
            pinnedLanguageIDs: ["en_US", "zh_TW"],
            availableModels: ASRModelCatalog.shared.models,
            appleSupportedLocales: ["zh_TW"],
            modelDownloadStates: [:],
            configuredCloudProviders: [],
            templates: [],
            engineState: EnginePopoverState(servers: [], isStopping: false, canStopServers: false, stopOnQuit: false, statusMessage: nil),
            storageStats: RecordingsStorageStats(fileCount: 0, totalBytes: 0),
            hotKeyConflicts: HotKeyConflictState(scratchpadConflict: false, pauseConflict: false, stopConflict: false),
            isRecordingActive: false
        )
        controller.update(state: emptyState)
        controller.selectSection(.engines)
        root.layoutSubtreeIfNeeded()

        let openAITestBtn = allButtons(in: root).first {
            $0.identifier?.rawValue == "openai" && $0.title == "Test"
        }
        expect(openAITestBtn != nil, "engines section has OpenAI Test button")
        openAITestBtn?.performClick(nil)
        expect(capturedCloudCompletions.count == 1, "clicking Test invokes onTestCloudProvider")
        expect(openAITestBtn?.isEnabled == false, "Test button is disabled while test is in flight")
        expect(
            allLabels(in: root).contains(where: { !$0.isHidden && $0.stringValue == "Testing connection…" }),
            "Testing connection label is visible while in flight"
        )

        // Background update(state:) while test is in flight must NOT clobber "Testing connection…"
        controller.update(state: emptyState)
        expect(
            allLabels(in: root).contains(where: { !$0.isHidden && $0.stringValue == "Testing connection…" }),
            "Testing connection label remains visible after background update(state:)"
        )
        expect(openAITestBtn?.isEnabled == false, "Test button stays disabled after background update(state:)")

        // Switching sections and returning while test is in flight must preserve disabled state and message
        controller.selectSection(.general)
        controller.selectSection(.engines)
        let rebuiltTestBtn = allButtons(in: root).first {
            $0.identifier?.rawValue == "openai" && $0.title == "Test"
        }
        expect(rebuiltTestBtn?.isEnabled == false, "rebuilt Test button remains disabled while first test is in flight")
        expect(
            allLabels(in: root).contains(where: { !$0.isHidden && $0.stringValue == "Testing connection…" }),
            "Testing connection label remains visible after switching sections"
        )

        // Complete the first test
        if let firstDone = capturedCloudCompletions.first {
            firstDone(true, "Connected to OpenAI.")
        }
        RunLoop.main.run(until: Date().addingTimeInterval(0.05))
        expect(rebuiltTestBtn?.isEnabled == true, "Test button re-enables when test completes")
        expect(
            allLabels(in: root).contains(where: { !$0.isHidden && $0.stringValue == "Connected to OpenAI." }),
            "completion message renders after test finishes"
        )

        // 4. Saving a cloud key updates configured badge even when actions.onSaveCloudKey does not re-push state
        let openAIKeyField = allSecureFields(in: root).first { field in
            field.superview?.subviews.contains(where: { ($0 as? NSButton)?.identifier?.rawValue == "openai" }) == true
        }
        let openAISaveBtn = allButtons(in: root).first {
            $0.identifier?.rawValue == "openai" && $0.title == "Save"
        }
        openAIKeyField?.stringValue = "sk-test-123456"
        openAISaveBtn?.performClick(nil)
        expect(openAIKeyField?.stringValue == "", "key field clears after saving")
        expect(
            allLabels(in: root).contains(where: { $0.stringValue == "Saved in Keychain" }),
            "status badge updates to Saved in Keychain after saving"
        )

        // 4b. Deleting cloud key updates badge to Not configured even without state re-push
        let openAIClearBtn = allButtons(in: root).first {
            $0.identifier?.rawValue == "openai" && $0.title == "Clear"
        }
        openAIClearBtn?.performClick(nil)
        expect(
            !allLabels(in: root).contains(where: { $0.stringValue == "Saved in Keychain" }),
            "status badge clears Saved in Keychain after deleting cloud key"
        )

        // 4c. Invalid custom OpenAI base URL does not overwrite saved customOpenAIModelID
        settings.customOpenAIBaseURL = "https://api.example.com"
        settings.customOpenAIModelID = "good-model"
        controller.selectSection(.general)
        controller.selectSection(.engines)
        let customBaseField = allLabels(in: root).first { $0.identifier?.rawValue == "custom_base_url" }
        let customModelField = allLabels(in: root).first { $0.identifier?.rawValue == "custom_model_id" }
        let customSaveBtn = allButtons(in: root).first {
            $0.identifier?.rawValue == "custom_openai" && $0.title == "Save"
        }
        customBaseField?.stringValue = "http://insecure.example.com"
        customModelField?.stringValue = "bad-model"
        customSaveBtn?.performClick(nil)
        expect(settings.customOpenAIBaseURL == "https://api.example.com", "invalid base URL is not persisted")
        expect(settings.customOpenAIModelID == "good-model", "invalid base URL blocks partial save of model ID")

        // 5. Manage Languages sheet must set isReleasedWhenClosed = false for ARC safety
        controller.openManageLanguagesSheet()
        if let sheet = controller.window?.attachedSheet {
            expect(!sheet.isReleasedWhenClosed, "manageLanguagesSheet disables isReleasedWhenClosed")
            controller.window?.endSheet(sheet)
        } else {
            expect(false, "openManageLanguagesSheet attaches sheet")
        }

        // 6. Save/Clear while a cloud test is in flight cancels stale completion and re-enables Test button
        capturedCloudCompletions.removeAll()
        controller.selectSection(.engines)
        let testBtnBeforeSave = allButtons(in: root).first {
            $0.identifier?.rawValue == "openai" && $0.title == "Test"
        }
        let keyFieldBeforeSave = allSecureFields(in: root).first { field in
            field.superview?.subviews.contains(where: { ($0 as? NSButton)?.identifier?.rawValue == "openai" }) == true
        }
        let saveBtnDuringTest = allButtons(in: root).first {
            $0.identifier?.rawValue == "openai" && $0.title == "Save"
        }
        testBtnBeforeSave?.performClick(nil)
        expect(capturedCloudCompletions.count == 1, "started in-flight test before Save")
        expect(testBtnBeforeSave?.isEnabled == false, "Test button disabled while in flight before Save")
        keyFieldBeforeSave?.stringValue = "sk-new-key"
        saveBtnDuringTest?.performClick(nil)
        expect(testBtnBeforeSave?.isEnabled == true, "Save clears in-flight state and re-enables Test button")
        expect(
            allLabels(in: root).contains(where: { !$0.isHidden && $0.stringValue == "Saved in Keychain." }),
            "Save message displays immediately instead of Testing connection…"
        )
        // Fire stale completion from before Save; it must NOT overwrite "Saved in Keychain."
        if let staleCompletion = capturedCloudCompletions.first {
            staleCompletion(false, "Stale error")
        }
        RunLoop.main.run(until: Date().addingTimeInterval(0.05))
        expect(
            allLabels(in: root).contains(where: { !$0.isHidden && $0.stringValue == "Saved in Keychain." })
                && !allLabels(in: root).contains(where: { !$0.isHidden && $0.stringValue == "Stale error" }),
            "stale test completion after Save is ignored"
        )

        // Same race check for Clear while a test is in flight
        capturedCloudCompletions.removeAll()
        testBtnBeforeSave?.performClick(nil)
        expect(capturedCloudCompletions.count == 1, "started in-flight test before Clear")
        let clearBtnDuringTest = allButtons(in: root).first {
            $0.identifier?.rawValue == "openai" && $0.title == "Clear"
        }
        clearBtnDuringTest?.performClick(nil)
        expect(testBtnBeforeSave?.isEnabled == true, "Clear cancels in-flight state and re-enables Test button")
        if let staleCompletion = capturedCloudCompletions.first {
            staleCompletion(false, "Stale clear error")
        }
        RunLoop.main.run(until: Date().addingTimeInterval(0.05))
        expect(
            !allLabels(in: root).contains(where: { !$0.isHidden && $0.stringValue == "Stale clear error" }),
            "stale test completion after Clear is ignored"
        )

        // 7. Search and clear search restores window.maxSize back to 10_000 x 10_000
        let initialMaxSize = controller.window?.maxSize ?? .zero
        expect(initialMaxSize.width >= 9_999, "initial window.maxSize.width is 10_000 (got \(initialMaxSize.width))")
        searchField?.stringValue = "folder"
        controller.controlTextDidChange(Notification(name: NSControl.textDidChangeNotification, object: searchField))
        searchField?.stringValue = ""
        controller.controlTextDidChange(Notification(name: NSControl.textDidChangeNotification, object: searchField))
        let restoredMaxSize = controller.window?.maxSize ?? .zero
        expect(
            restoredMaxSize.width >= 9_999 && restoredMaxSize.height >= 9_999,
            "clearing search restores window.maxSize (got \(restoredMaxSize))"
        )
    }

    private static func allPopUps(in view: NSView) -> [NSPopUpButton] {
        var out: [NSPopUpButton] = []
        if let pop = view as? NSPopUpButton { out.append(pop) }
        for sub in view.subviews { out.append(contentsOf: allPopUps(in: sub)) }
        return out
    }

    private static func allSecureFields(in view: NSView) -> [NSSecureTextField] {
        var out: [NSSecureTextField] = []
        if let field = view as? NSSecureTextField { out.append(field) }
        for sub in view.subviews { out.append(contentsOf: allSecureFields(in: sub)) }
        return out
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
