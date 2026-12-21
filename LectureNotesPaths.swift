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
        let bundleURL = Bundle.main.bundleURL
        if bundleURL.pathExtension == "app",
           let resourceURL = Bundle.main.resourceURL,
           FileManager.default.fileExists(atPath: resourceURL.appendingPathComponent("asr-catalog.json").path)
            || FileManager.default.fileExists(atPath: resourceURL.appendingPathComponent("lecture-recorder").path) {
            return resourceURL
        }
        return projectRootURL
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
