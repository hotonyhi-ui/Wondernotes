import Foundation

struct NoteTemplate: Equatable, Identifiable {
    let id: String
    let name: String
    let fileURL: URL
    let body: String
}

enum TemplateStore {
    static var defaultDirectory: URL { LectureNotesPaths.templatesDirectoryURL }

    static let defaultTemplateID = "concise-summary"

    private static let builtInOrder = [
        "concise-summary",
        "study-guide",
        "exam-qa",
        "clinical-case",
    ]

    private static let builtInTemplates: [(filename: String, content: String)] = [
        (
            "concise-summary.md",
            """
            <!-- title: Concise Summary -->
            # Summary
            One or two short sentences.
            # Main points
            - bullet points of the main points
            """
        ),
        (
            "study-guide.md",
            """
            <!-- title: Detailed Study Guide -->
            # Summary
            Two or three concise sentences summarizing the core topic and scope.
            # Key Concepts & Definitions
            - Term or concept: clear definition and role from the lecture
            # Mechanisms & Processes
            - Step-by-step explanations, workflows, or cause-and-effect relationships
            # High-Yield Takeaways
            - Most important principles and exam-relevant conclusions
            """
        ),
        (
            "exam-qa.md",
            """
            <!-- title: Exam Q&A / Active Recall -->
            # Summary
            One or two short sentences summarizing the lecture.
            # High-Yield Points
            - Core facts, formulas, or distinctions likely to be tested
            # Practice Questions & Answers
            - **Q:** Focused recall question based on the lecture?
              **A:** Concise, accurate answer strictly from the lecture.
            """
        ),
        (
            "clinical-case.md",
            """
            <!-- title: Clinical / Case Breakdown -->
            # Summary
            One or two short sentences summarizing the clinical case or topic.
            # Pathophysiology & Mechanism
            - Underlying etiology, mechanism, or biological process discussed
            # Clinical Presentation & Diagnostics
            - Key signs, symptoms, findings, and diagnostic criteria mentioned
            # Management & Key Takeaways
            - Treatment, workup, clinical reasoning, and key pearls
            """
        ),
    ]

    private static let maxTemplateBytes = 1 * 1024 * 1024

    static func ensureBuiltInTemplates(in directory: URL = defaultDirectory) {
        let fm = FileManager.default
        do {
            try fm.createDirectory(
                at: directory,
                withIntermediateDirectories: true,
                attributes: [.posixPermissions: 0o700]
            )
        } catch {
            return
        }

        for item in builtInTemplates {
            let fileURL = directory.appendingPathComponent(item.filename)
            // Seed only when missing so user edits to built-in templates are never overwritten.
            guard !fm.fileExists(atPath: fileURL.path) else { continue }
            let text = item.content + "\n"
            try? text.write(to: fileURL, atomically: true, encoding: .utf8)
        }
    }

    static func parseTemplateFile(at url: URL) -> NoteTemplate? {
        guard let values = try? url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey]),
              values.isSymbolicLink != true,
              values.isRegularFile == true,
              (values.fileSize ?? 0) <= maxTemplateBytes,
              let raw = try? String(contentsOf: url, encoding: .utf8) else {
            return nil
        }
        return parseTemplateContent(raw, fileURL: url)
    }

    private static func parseTemplateContent(_ raw: String, fileURL url: URL) -> NoteTemplate? {
        let withoutBOM = raw.hasPrefix("\u{FEFF}") ? String(raw.dropFirst()) : raw
        let normalized = withoutBOM
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
        guard !normalized.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return nil
        }

        let id = url.deletingPathExtension().lastPathComponent
        let lines = normalized.components(separatedBy: "\n")
        let name: String
        let rawBody: String

        if let firstLine = lines.first, let extractedTitle = extractTitleComment(from: firstLine) {
            name = extractedTitle
            rawBody = lines.dropFirst().joined(separator: "\n")
        } else {
            name = derivedTitle(from: id)
            rawBody = normalized
        }

        let body = rawBody.trimmingCharacters(in: .newlines)
        guard !body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return nil
        }

        return NoteTemplate(id: id, name: name, fileURL: url, body: body)
    }

    private static func inMemoryBuiltInTemplates(in directory: URL) -> [NoteTemplate] {
        builtInTemplates.compactMap { item in
            let fileURL = directory.appendingPathComponent(item.filename)
            return parseTemplateContent(item.content, fileURL: fileURL)
        }
    }

    static func loadTemplates(in directory: URL = defaultDirectory) -> [NoteTemplate] {
        ensureBuiltInTemplates(in: directory)

        let fm = FileManager.default
        guard let entries = try? fm.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey],
            options: [.skipsHiddenFiles]
        ) else {
            return inMemoryBuiltInTemplates(in: directory)
        }

        let templates = entries.compactMap { url -> NoteTemplate? in
            guard url.pathExtension.lowercased() == "md" else { return nil }
            guard let values = try? url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey]),
                  values.isSymbolicLink != true,
                  values.isRegularFile == true,
                  (values.fileSize ?? 0) <= maxTemplateBytes else {
                return nil
            }
            return parseTemplateFile(at: url)
        }

        let orderIndex = Dictionary(uniqueKeysWithValues: builtInOrder.enumerated().map { ($1, $0) })
        return templates.sorted { lhs, rhs in
            switch (orderIndex[lhs.id], orderIndex[rhs.id]) {
            case let (l?, r?):
                return l < r
            case (_?, nil):
                return true
            case (nil, _?):
                return false
            case (nil, nil):
                let cmp = lhs.name.localizedCaseInsensitiveCompare(rhs.name)
                if cmp != .orderedSame {
                    return cmp == .orderedAscending
                }
                return lhs.id.localizedCaseInsensitiveCompare(rhs.id) == .orderedAscending
            }
        }
    }

    private static func extractTitleComment(from line: String) -> String? {
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        guard trimmed.hasPrefix("<!--"), trimmed.hasSuffix("-->") else {
            return nil
        }
        let inner = trimmed
            .dropFirst(4)
            .dropLast(3)
            .trimmingCharacters(in: .whitespaces)
        guard inner.lowercased().hasPrefix("title:") else {
            return nil
        }
        let title = inner.dropFirst("title:".count).trimmingCharacters(in: .whitespaces)
        return title.isEmpty ? nil : title
    }

    private static func derivedTitle(from id: String) -> String {
        let words = id
            .split { $0 == "-" || $0 == "_" }
            .map { segment -> String in
                let s = String(segment)
                guard let first = s.first else { return "" }
                return first.uppercased() + s.dropFirst()
            }
            .filter { !$0.isEmpty }
        return words.isEmpty ? id : words.joined(separator: " ")
    }
}
