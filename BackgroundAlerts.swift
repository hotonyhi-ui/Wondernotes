import AppKit
import Foundation
import UserNotifications

enum NoteQuickOpen {
    static func obsidianURL(forFilePath path: String) -> URL? {
        let trimmed = path.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return nil
        }
        let standardized = URL(fileURLWithPath: trimmed).standardizedFileURL.path
        var components = URLComponents()
        components.scheme = "obsidian"
        components.host = "open"
        components.queryItems = [URLQueryItem(name: "path", value: standardized)]
        return components.url
    }

    private static let allowedNoteExtensions: Set<String> = ["md", "markdown", "txt"]

    static func isSafeNoteFile(at url: URL) -> Bool {
        guard let values = try? url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey]),
              values.isSymbolicLink != true,
              values.isRegularFile == true else {
            return false
        }
        let resolved = url.resolvingSymlinksInPath().standardizedFileURL
        guard allowedNoteExtensions.contains(resolved.pathExtension.lowercased()),
              !FileManager.default.isExecutableFile(atPath: resolved.path) else {
            return false
        }
        return true
    }

    @discardableResult
    static func openInObsidian(path: String) -> Bool {
        let trimmed = path.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }
        let fileURL = URL(fileURLWithPath: trimmed).standardizedFileURL
        guard isSafeNoteFile(at: fileURL),
              let url = obsidianURL(forFilePath: fileURL.path) else {
            return false
        }
        return NSWorkspace.shared.open(url)
    }

    @discardableResult
    static func openInDefaultApp(path: String) -> Bool {
        let trimmed = path.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }
        let url = URL(fileURLWithPath: trimmed).standardizedFileURL
        guard isSafeNoteFile(at: url) else {
            return false
        }
        return NSWorkspace.shared.open(url)
    }

    private static let obsidianCacheLock = NSLock()
    private static var cachedObsidianInstalled: Bool?

    @discardableResult
    static func refreshObsidianInstalledCache() -> Bool {
        let installed = NotesDestination.isObsidianInstalled()
        obsidianCacheLock.lock()
        cachedObsidianInstalled = installed
        obsidianCacheLock.unlock()
        return installed
    }

    static var isObsidianInstalled: Bool {
        obsidianCacheLock.lock()
        let cached = cachedObsidianInstalled
        obsidianCacheLock.unlock()
        if let cached {
            return cached
        }
        return refreshObsidianInstalledCache()
    }

    @discardableResult
    static func revealInFinder(path: String) -> Bool {
        let trimmed = path.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return false
        }
        let standardized = URL(fileURLWithPath: trimmed).standardizedFileURL
        guard FileManager.default.fileExists(atPath: standardized.path) else {
            return false
        }
        NSWorkspace.shared.activateFileViewerSelecting([standardized])
        return true
    }
}

final class BackgroundNotifier: NSObject, UNUserNotificationCenterDelegate {
    var onOpenNote: ((String) -> Void)?
    var silenceNotificationsEnabled: Bool = true
    var noteSavedNotificationsEnabled: Bool = true

    // Unbundled CLI/root binaries lack a .app bundle and crash in UNUserNotificationCenter.current().
    static var isNotificationCenterAvailable: Bool {
        guard let bundleID = Bundle.main.bundleIdentifier, !bundleID.isEmpty else {
            return false
        }
        return Bundle.main.bundleURL.pathExtension == "app"
    }

    func setup() {
        guard Self.isNotificationCenterAvailable else { return }
        let center = UNUserNotificationCenter.current()
        center.delegate = self
        center.requestAuthorization(options: [.alert]) { _, _ in }
    }

    private func isInBackground(isWindowVisible: Bool) -> Bool {
        !(NSApp?.isActive ?? false) || !isWindowVisible
    }

    func notifySilenceDetectedIfInBackground(isWindowVisible: Bool) {
        guard silenceNotificationsEnabled,
              Self.isNotificationCenterAvailable,
              isInBackground(isWindowVisible: isWindowVisible) else {
            return
        }
        let content = UNMutableNotificationContent()
        content.title = L10n.tr("notification.silence.title")
        content.body = L10n.tr("notification.silence.body")
        let request = UNNotificationRequest(
            identifier: "com.tony.lecturenotes.silence",
            content: content,
            trigger: nil
        )
        UNUserNotificationCenter.current().add(request, withCompletionHandler: nil)
    }

    func notifyNoteSavedIfInBackground(notePath: String, isWindowVisible: Bool) {
        guard noteSavedNotificationsEnabled,
              Self.isNotificationCenterAvailable,
              isInBackground(isWindowVisible: isWindowVisible) else {
            return
        }
        let content = UNMutableNotificationContent()
        content.title = L10n.tr("notification.note_saved.title")
        content.body = URL(fileURLWithPath: notePath).lastPathComponent
        content.userInfo = ["notePath": notePath]
        let request = UNNotificationRequest(
            identifier: "com.tony.lecturenotes.note-saved-\(UUID().uuidString)",
            content: content,
            trigger: nil
        )
        UNUserNotificationCenter.current().add(request, withCompletionHandler: nil)
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner])
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        if let notePath = response.notification.request.content.userInfo["notePath"] as? String {
            DispatchQueue.main.async { [weak self] in
                if let onOpenNote = self?.onOpenNote {
                    onOpenNote(notePath)
                } else {
                    _ = NoteQuickOpen.openInDefaultApp(path: notePath)
                }
                completionHandler()
            }
        } else {
            completionHandler()
        }
    }
}
