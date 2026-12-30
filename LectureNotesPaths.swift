import Foundation

enum LectureNotesPaths {
    static let rootEnvironmentKey = "LECTURE_NOTES_ROOT"

    private static var fallbackExecutableURL: URL {
        if let url = Bundle.main.executableURL {
            return url
        }
        if let arg0 = CommandLine.arguments.first, !arg0.isEmpty {
            return URL(fileURLWithPath: arg0)
        }
        return URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
    }

    static var projectRootURL: URL {
        resolveProjectRoot(
            environment: ProcessInfo.processInfo.environment,
            executableURL: fallbackExecutableURL,
            bundleURL: Bundle.main.bundleURL,
            currentDirectoryURL: URL(
                fileURLWithPath: FileManager.default.currentDirectoryPath,
                isDirectory: true
            )
        )
    }

    static var resourcesURL: URL {
        resolveResourcesURL(
            bundleURL: Bundle.main.bundleURL,
            resourceURL: Bundle.main.resourceURL,
            executableURL: fallbackExecutableURL,
            projectRootURL: projectRootURL
        )
    }

    /// Helpers copied into `Contents/Resources` report that folder as `Bundle.main`,
    /// not the enclosing `.app`. Resolve the catalog from the real resources directory.
    static func resolveResourcesURL(
        bundleURL: URL,
        resourceURL: URL?,
        executableURL: URL,
        projectRootURL: URL
    ) -> URL {
        let fm = FileManager.default
        func hasBundleResources(_ url: URL) -> Bool {
            fm.fileExists(atPath: url.appendingPathComponent("asr-catalog.json").path)
                || fm.fileExists(atPath: url.appendingPathComponent("lecture-recorder").path)
        }

        if let resourceURL, hasBundleResources(resourceURL) {
            return resourceURL
        }

        let starts = [executableURL, bundleURL, resourceURL].compactMap { $0 }
        for start in starts {
            if let found = enclosingAppResources(from: start), hasBundleResources(found) {
                return found
            }
            var current = start.standardizedFileURL
            var isDirectory: ObjCBool = false
            if fm.fileExists(atPath: current.path, isDirectory: &isDirectory), !isDirectory.boolValue {
                current = current.deletingLastPathComponent()
            }
            if current.lastPathComponent == "Resources", hasBundleResources(current) {
                return current
            }
        }
        return projectRootURL
    }

    private static func enclosingAppResources(from start: URL) -> URL? {
        var current = start.standardizedFileURL
        var isDirectory: ObjCBool = false
        if FileManager.default.fileExists(atPath: current.path, isDirectory: &isDirectory), !isDirectory.boolValue {
            current = current.deletingLastPathComponent()
        }
        for _ in 0..<8 {
            if current.pathExtension == "app" {
                return current.appendingPathComponent("Contents/Resources", isDirectory: true)
            }
            if current.lastPathComponent == "Contents" {
                let appURL = current.deletingLastPathComponent()
                if appURL.pathExtension == "app" {
                    return current.appendingPathComponent("Resources", isDirectory: true)
                }
            }
            let parent = current.deletingLastPathComponent()
            if parent.path == current.path {
                break
            }
            current = parent
        }
        return nil
    }

    static var recordingsDirectoryURL: URL {
        projectRootURL.appendingPathComponent("recordings", isDirectory: true)
    }

    static var modelsRootURL: URL {
        projectRootURL.appendingPathComponent("models", isDirectory: true)
    }

    static var templatesDirectoryURL: URL {
        projectRootURL.appendingPathComponent("templates", isDirectory: true)
    }

    static var isBundledApp: Bool {
        isRunningInAppBundle(
            bundleURL: Bundle.main.bundleURL,
            executableURL: fallbackExecutableURL
        )
    }

    static func isRunningInAppBundle(bundleURL: URL, executableURL: URL) -> Bool {
        enclosingAppResources(from: bundleURL) != nil
            || enclosingAppResources(from: executableURL) != nil
    }

    private static func isSafeSingleComponent(_ name: String) -> Bool {
        guard !name.isEmpty,
              name.trimmingCharacters(in: .whitespacesAndNewlines) == name,
              name != ".",
              name != "..",
              !name.contains("/"),
              !name.contains("\\"),
              !name.contains("\0") else {
            return false
        }
        return name.unicodeScalars.allSatisfy { !CharacterSet.controlCharacters.contains($0) }
    }

    private static func isContained(_ fileURL: URL, inside directoryURL: URL) -> Bool {
        let dirResolved = directoryURL.resolvingSymlinksInPath().standardizedFileURL.path
        let fileResolved = fileURL.resolvingSymlinksInPath().standardizedFileURL.path
        let prefix = dirResolved.hasSuffix("/") ? dirResolved : dirResolved + "/"
        return fileResolved.hasPrefix(prefix)
    }

    static var catalogFileURL: URL {
        let bundledCatalog = resourcesURL.appendingPathComponent("asr-catalog.json")
        if isBundledApp, FileManager.default.fileExists(atPath: bundledCatalog.path) {
            return bundledCatalog
        }
        let projectCatalog = projectRootURL.appendingPathComponent("asr-catalog.json")
        if FileManager.default.fileExists(atPath: projectCatalog.path) {
            return projectCatalog
        }
        return bundledCatalog
    }

    static var customModelsFileURL: URL {
        projectRootURL.appendingPathComponent("custom-asr-models.json")
    }

    static var liveLogURL: URL {
        projectRootURL.appendingPathComponent("live-transcript.log")
    }

    static func helperPath(_ name: String) -> String {
        resolveHelperPath(
            name,
            projectRootURL: projectRootURL,
            resourcesURL: resourcesURL,
            isBundledApp: isBundledApp
        )
    }

    static func resolveHelperPath(
        _ name: String,
        projectRootURL: URL,
        resourcesURL: URL,
        isBundledApp: Bool
    ) -> String {
        guard isSafeSingleComponent(name) else {
            return ""
        }
        let fm = FileManager.default
        let bundled = resourcesURL.appendingPathComponent(name)
        if isBundledApp {
            if fm.fileExists(atPath: bundled.path), isContained(bundled, inside: resourcesURL) {
                return bundled.path
            }
            return ""
        }
        let projectHelper = projectRootURL.appendingPathComponent(name)
        let projectHelperIsSymlink = (try? projectHelper.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink) == true
        let projectHelperExists = fm.fileExists(atPath: projectHelper.path) || projectHelperIsSymlink
        if projectHelperExists && !isContained(projectHelper, inside: projectRootURL) {
            if fm.fileExists(atPath: bundled.path), isContained(bundled, inside: resourcesURL) {
                return bundled.path
            }
            return ""
        }
        if looksLikeCheckout(projectRootURL),
           fm.fileExists(atPath: projectHelper.path),
           isContained(projectHelper, inside: projectRootURL) {
            return projectHelper.path
        }
        if fm.fileExists(atPath: bundled.path), isContained(bundled, inside: resourcesURL) {
            return bundled.path
        }
        return projectHelper.path
    }

    static func resolveProjectRoot(
        environment: [String: String],
        executableURL: URL,
        bundleURL: URL,
        currentDirectoryURL: URL
    ) -> URL {
        let bundled = isRunningInAppBundle(bundleURL: bundleURL, executableURL: executableURL)
        #if WONDERNOTES_RELEASE
        let allowOverride = !bundled
        #else
        let allowOverride = true
        #endif
        if allowOverride,
           let override = environment[rootEnvironmentKey]?.trimmingCharacters(in: .whitespacesAndNewlines),
           !override.isEmpty {
            return URL(fileURLWithPath: override, isDirectory: true).standardizedFileURL
        }

        let starts = bundled ? [bundleURL, executableURL] : [bundleURL, executableURL, currentDirectoryURL]
        for start in starts {
            if let found = walkUpForCheckout(from: start) {
                return found
            }
        }

        let support = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/Lecture Notes", isDirectory: true)
        try? FileManager.default.createDirectory(
            at: support,
            withIntermediateDirectories: true,
            attributes: [.posixPermissions: 0o700]
        )
        return support.standardizedFileURL
    }

    private static func walkUpForCheckout(from start: URL) -> URL? {
        var current = start.standardizedFileURL
        var isDirectory: ObjCBool = false
        if FileManager.default.fileExists(atPath: current.path, isDirectory: &isDirectory), !isDirectory.boolValue {
            current = current.deletingLastPathComponent()
        }

        for _ in 0..<8 {
            if looksLikeCheckout(current) {
                return current
            }
            let parent = current.deletingLastPathComponent()
            if parent.path == current.path {
                break
            }
            current = parent
        }
        return nil
    }

    static func looksLikeCheckout(_ url: URL) -> Bool {
        let fm = FileManager.default
        let hasCatalog = fm.fileExists(atPath: url.appendingPathComponent("asr-catalog.json").path)
        let hasBuild = fm.fileExists(atPath: url.appendingPathComponent("build.sh").path)
        let hasAppSource = fm.fileExists(atPath: url.appendingPathComponent("LectureNotesApp.swift").path)
        return hasCatalog && (hasBuild || hasAppSource)
    }
}
