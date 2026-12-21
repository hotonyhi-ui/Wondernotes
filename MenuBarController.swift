import AppKit
import Foundation

struct MenuBarState: Equatable {
    enum Phase: Equatable {
        case idle
        case recording
        case paused
        case silenceDetected
        case makingNote(String)
        case recordingSaved
        case noteSaved
        case problem
    }

    var phase: Phase
    var elapsedText: String
    var statusDetail: String
    var isWindowVisible: Bool
    var canStart: Bool
    var canPause: Bool
    var isPaused: Bool
    var canStop: Bool
    var canMakeNote: Bool
    var lastNotePath: String?
    var canStopServers: Bool
    var isFloatingPillVisible: Bool = false
    var isFloatingScratchpadExpanded: Bool = false
    var scratchpadShortcutLabel: String = "⌃⌥N"
    var pauseShortcutLabel: String = "⌃⌥P"
    var stopShortcutLabel: String = "⌃⌥S"

    static func compactMakingNoteLabel(_ status: String) -> String {
        if status.hasPrefix("Summarizing part "), let ofRange = status.range(of: " of ") {
            let prefixEnd = status.index(status.startIndex, offsetBy: "Summarizing part ".count)
            if prefixEnd <= ofRange.lowerBound {
                let part = status[prefixEnd..<ofRange.lowerBound].trimmingCharacters(in: .whitespaces)
                let totalRaw = status[ofRange.upperBound...].trimmingCharacters(in: .whitespacesAndNewlines)
                let total = totalRaw.trimmingCharacters(in: CharacterSet(charactersIn: "…."))
                if !part.isEmpty, !total.isEmpty {
                    return "Part \(part)/\(total)…"
                }
            }
        }
        if status.hasPrefix("Condensing") {
            return "Condensing…"
        }
        if status.hasPrefix("Combining") {
            return "Combining…"
        }
        if status.hasPrefix("Transcribing") {
            return "Transcribing…"
        }
        if status.hasPrefix("Saving") {
            return "Saving…"
        }
        if status.hasPrefix("Summarizing") {
            return "Summarizing…"
        }
        return "Making note…"
    }

    var buttonTitle: String {
        switch phase {
        case .recording, .paused:
            return " \(elapsedText)"
        case .silenceDetected:
            return " No audio \(elapsedText)"
        case .makingNote(let status):
            return " \(Self.compactMakingNoteLabel(status))"
        case .idle, .recordingSaved, .noteSaved, .problem:
            return ""
        }
    }
}

struct MenuBarActions {
    var onToggleWindow: () -> Void
    var onStartRecording: () -> Void
    var onTogglePause: () -> Void
    var onStopRecording: () -> Void
    var onMakeNote: () -> Void
    var onOpenLastNote: () -> Void
    var onOpenLastNoteInObsidian: () -> Void
    var onRevealLastNoteInFinder: () -> Void
    var onStopServers: () -> Void
    var onQuit: () -> Void
    var onToggleFloatingPill: (() -> Void)? = nil
    var onToggleFloatingScratchpad: (() -> Void)? = nil
    var onOpenSettings: (() -> Void)? = nil
}

final class MenuBarController: NSObject {
    private let statusItem: NSStatusItem
    private let menu = NSMenu()
    private let actions: MenuBarActions

    private let statusMenuItem = NSMenuItem(title: "Ready.", action: nil, keyEquivalent: "")
    private let toggleWindowItem = NSMenuItem(title: "Hide Lecture Notes", action: #selector(handleToggleWindow), keyEquivalent: "")
    private let togglePillItem = NSMenuItem(title: "Show Floating Mini-Pill", action: #selector(handleToggleFloatingPill), keyEquivalent: "")
    private let toggleScratchpadItem = NSMenuItem(title: "Open Floating Scratchpad (⌃⌥N)", action: #selector(handleToggleFloatingScratchpad), keyEquivalent: "")
    private let startItem = NSMenuItem(title: "Start recording", action: #selector(handleStartRecording), keyEquivalent: "")
    private let pauseItem = NSMenuItem(title: "Pause (⌃⌥P)", action: #selector(handleTogglePause), keyEquivalent: "")
    private let stopItem = NSMenuItem(title: "Stop recording (⌃⌥S)", action: #selector(handleStopRecording), keyEquivalent: "")
    private let makeNoteItem = NSMenuItem(title: "Make note", action: #selector(handleMakeNote), keyEquivalent: "")
    private let openNoteItem = NSMenuItem(title: "Open last note", action: #selector(handleOpenLastNote), keyEquivalent: "")
    private let openObsidianItem = NSMenuItem(title: "Open last note in Obsidian", action: #selector(handleOpenLastNoteInObsidian), keyEquivalent: "")
    private let revealFinderItem = NSMenuItem(title: "Reveal last note in Finder", action: #selector(handleRevealLastNoteInFinder), keyEquivalent: "")
    private let stopServersItem = NSMenuItem(title: "Stop ASR servers", action: #selector(handleStopServers), keyEquivalent: "")
    private let settingsItem = NSMenuItem(title: "Settings…", action: #selector(handleOpenSettings), keyEquivalent: ",")
    private let quitItem = NSMenuItem(title: "Quit Lecture Notes", action: #selector(handleQuit), keyEquivalent: "q")

    init(actions: MenuBarActions) {
        self.actions = actions
        self.statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        self.statusItem.autosaveName = "com.tony.lecturenotes.statusbar"
        super.init()

        menu.autoenablesItems = false
        statusMenuItem.isEnabled = false

        let interactiveItems = [
            toggleWindowItem,
            togglePillItem,
            toggleScratchpadItem,
            startItem,
            pauseItem,
            stopItem,
            makeNoteItem,
            openNoteItem,
            openObsidianItem,
            revealFinderItem,
            stopServersItem,
            settingsItem,
            quitItem,
        ]
        for item in interactiveItems {
            item.target = self
        }

        menu.addItem(statusMenuItem)
        menu.addItem(toggleWindowItem)
        menu.addItem(togglePillItem)
        menu.addItem(toggleScratchpadItem)
        menu.addItem(.separator())
        menu.addItem(startItem)
        menu.addItem(pauseItem)
        menu.addItem(stopItem)
        menu.addItem(makeNoteItem)
        menu.addItem(.separator())
        menu.addItem(openNoteItem)
        menu.addItem(openObsidianItem)
        menu.addItem(revealFinderItem)
        menu.addItem(.separator())
        menu.addItem(stopServersItem)
        menu.addItem(settingsItem)
        menu.addItem(quitItem)

        statusItem.menu = menu
        if let button = statusItem.button {
            button.toolTip = "Lecture Notes"
            applySymbol(name: "waveform.circle", color: nil, to: button)
        }
    }

    func update(_ state: MenuBarState) {
        if let button = statusItem.button {
            let (symbolName, symbolColor) = symbolAppearance(for: state.phase)
            applySymbol(name: symbolName, color: symbolColor, to: button)

            let title = state.buttonTitle
            if title.isEmpty {
                button.attributedTitle = NSAttributedString(string: "")
                button.imagePosition = .imageOnly
            } else {
                let font = NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .medium)
                button.attributedTitle = NSAttributedString(string: title, attributes: [.font: font])
                button.imagePosition = .imageLeading
            }
        }

        statusMenuItem.title = statusSummary(for: state)
        toggleWindowItem.title = state.isWindowVisible ? "Hide Lecture Notes" : "Show Lecture Notes"
        togglePillItem.title = state.isFloatingPillVisible ? "Hide Floating Mini-Pill" : "Show Floating Mini-Pill"
        let spLabel = state.scratchpadShortcutLabel.isEmpty ? "" : " (\(state.scratchpadShortcutLabel))"
        toggleScratchpadItem.title = (state.isFloatingPillVisible && state.isFloatingScratchpadExpanded)
            ? "Collapse Floating Scratchpad\(spLabel)"
            : "Open Floating Scratchpad\(spLabel)"

        let isActiveSession: Bool
        switch state.phase {
        case .recording, .paused, .silenceDetected:
            isActiveSession = true
        case .idle, .makingNote, .recordingSaved, .noteSaved, .problem:
            isActiveSession = false
        }

        startItem.isHidden = isActiveSession
        startItem.isEnabled = state.canStart

        let pLabel = state.pauseShortcutLabel.isEmpty ? "" : " (\(state.pauseShortcutLabel))"
        pauseItem.isHidden = !isActiveSession
        pauseItem.title = state.isPaused ? "Resume\(pLabel)" : "Pause\(pLabel)"
        pauseItem.isEnabled = state.canPause

        let sLabel = state.stopShortcutLabel.isEmpty ? "" : " (\(state.stopShortcutLabel))"
        stopItem.isHidden = !isActiveSession
        stopItem.title = "Stop recording\(sLabel)"
        stopItem.isEnabled = state.canStop

        makeNoteItem.isEnabled = state.canMakeNote
        openNoteItem.isEnabled = state.lastNotePath != nil
        openObsidianItem.isHidden = !NoteQuickOpen.isObsidianInstalled
        openObsidianItem.isEnabled = state.lastNotePath != nil && NoteQuickOpen.isObsidianInstalled
        revealFinderItem.isEnabled = state.lastNotePath != nil
        stopServersItem.isEnabled = state.canStopServers
    }

    private func symbolAppearance(for phase: MenuBarState.Phase) -> (String, NSColor?) {
        switch phase {
        case .recording:
            return ("record.circle.fill", .systemRed)
        case .paused:
            return ("pause.circle.fill", .systemOrange)
        case .silenceDetected, .problem:
            return ("exclamationmark.triangle.fill", .systemOrange)
        case .makingNote:
            return ("doc.text", nil)
        case .idle, .recordingSaved, .noteSaved:
            return ("waveform.circle", nil)
        }
    }

    private func applySymbol(name: String, color: NSColor?, to button: NSStatusBarButton) {
        let baseConfig = NSImage.SymbolConfiguration(pointSize: 13, weight: .medium)
        let config: NSImage.SymbolConfiguration
        if let color {
            config = baseConfig.applying(NSImage.SymbolConfiguration(paletteColors: [color]))
        } else {
            config = baseConfig
        }
        let image = NSImage(systemSymbolName: name, accessibilityDescription: "Lecture Notes")?.withSymbolConfiguration(config)
        image?.isTemplate = (color == nil)
        button.image = image
    }

    private func statusSummary(for state: MenuBarState) -> String {
        switch state.phase {
        case .recording:
            return state.elapsedText.isEmpty ? "Recording" : "Recording · \(state.elapsedText)"
        case .paused:
            return state.elapsedText.isEmpty ? "Paused" : "Paused · \(state.elapsedText)"
        case .silenceDetected:
            return state.elapsedText.isEmpty ? "Silence detected" : "Silence detected · \(state.elapsedText)"
        case .makingNote(let detail):
            return detail.isEmpty ? "Making note…" : detail
        case .recordingSaved:
            return state.statusDetail.isEmpty ? "Recording saved." : state.statusDetail
        case .noteSaved:
            return state.statusDetail.isEmpty ? "Note saved." : state.statusDetail
        case .problem:
            return state.statusDetail.isEmpty ? "Problem" : state.statusDetail
        case .idle:
            return state.statusDetail.isEmpty ? "Ready." : state.statusDetail
        }
    }

    @objc private func handleToggleWindow() {
        actions.onToggleWindow()
    }

    @objc private func handleToggleFloatingPill() {
        actions.onToggleFloatingPill?()
    }

    @objc private func handleToggleFloatingScratchpad() {
        actions.onToggleFloatingScratchpad?()
    }

    @objc private func handleStartRecording() {
        actions.onStartRecording()
    }

    @objc private func handleTogglePause() {
        actions.onTogglePause()
    }

    @objc private func handleStopRecording() {
        actions.onStopRecording()
    }

    @objc private func handleMakeNote() {
        actions.onMakeNote()
    }

    @objc private func handleOpenLastNote() {
        actions.onOpenLastNote()
    }

    @objc private func handleOpenLastNoteInObsidian() {
        actions.onOpenLastNoteInObsidian()
    }

    @objc private func handleRevealLastNoteInFinder() {
        actions.onRevealLastNoteInFinder()
    }

    @objc private func handleStopServers() {
        actions.onStopServers()
    }

    @objc private func handleOpenSettings() {
        actions.onOpenSettings?()
    }

    @objc private func handleQuit() {
        actions.onQuit()
    }
}
