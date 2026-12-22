import Foundation

enum LectureNotesPaths {
    static let rootEnvironmentKey = "LECTURE_NOTES_ROOT"

    static var projectRootURL: URL {
        resolveProjectRoot(
            environment: ProcessInfo.processInfo.environment,
            executableURL: Bundle.main.executableURL
                ?? URL(fileURLWithPath: CommandLine.arguments[0]),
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
            executableURL: Bundle.main.executableURL
                ?? URL(fileURLWithPath: CommandLine.arguments[0]),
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

    static var catalogFileURL: URL {
        let projectCatalog = projectRootURL.appendingPathComponent("asr-catalog.json")
        if FileManager.default.fileExists(atPath: projectCatalog.path) {
            return projectCatalog
        }
        return resourcesURL.appendingPathComponent("asr-catalog.json")
    }

    static var customModelsFileURL: URL {
        projectRootURL.appendingPathComponent("custom-asr-models.json")
    }

    static var liveLogURL: URL {
        projectRootURL.appendingPathComponent("live-transcript.log")
    }

    static func helperPath(_ name: String) -> String {
        let projectHelper = projectRootURL.appendingPathComponent(name)
        if looksLikeCheckout(projectRootURL),
           FileManager.default.fileExists(atPath: projectHelper.path) {
            return projectHelper.path
        }
        let bundled = resourcesURL.appendingPathComponent(name)
        if FileManager.default.fileExists(atPath: bundled.path) {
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
        if let override = environment[rootEnvironmentKey]?.trimmingCharacters(in: .whitespacesAndNewlines),
           !override.isEmpty {
            return URL(fileURLWithPath: override, isDirectory: true).standardizedFileURL
        }

        let starts = [bundleURL, executableURL, currentDirectoryURL]
        for start in starts {
            if let found = walkUpForCheckout(from: start) {
                return found
            }
        }

        let support = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/Lecture Notes", isDirectory: true)
        try? FileManager.default.createDirectory(at: support, withIntermediateDirectories: true)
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
