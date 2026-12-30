import AppKit
import AVFoundation
import Foundation

enum SpaceColor: String, Codable, CaseIterable {
    case blue
    case green
    case purple
    case orange
    case pink
    case gray

    var nsColor: NSColor {
        switch self {
        case .blue: return .systemBlue
        case .green: return .systemGreen
        case .purple: return .systemPurple
        case .orange: return .systemOrange
        case .pink: return .systemPink
        case .gray: return .systemGray
        }
    }

    var displayName: String {
        switch self {
        case .blue: return "Blue"
        case .green: return "Green"
        case .purple: return "Purple"
        case .orange: return "Orange"
        case .pink: return "Pink"
        case .gray: return "Gray"
        }
    }
}

struct SpaceRecord: Codable, Equatable, Identifiable {
    let id: String
    var name: String
    var color: SpaceColor
    var createdAt: Date
}

struct LectureRecord: Codable, Equatable, Identifiable {
    let id: String
    var title: String
    var spaceID: String?
    var createdAt: Date
    var updatedAt: Date
    var durationSeconds: Double
    var audioFileName: String?
    var notesFileName: String?
    var transcriptFileName: String?
    var summaryFileName: String?
    var obsidianNotePath: String?
    var localeIdentifier: String?
    var modelID: String?
    var templateID: String?

    var displayTitle: String {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty {
            return trimmed
        }
        if !LectureLibraryStore.isLectureStampStem(id) {
            let trimmedID = id.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmedID.isEmpty {
                return trimmedID
            }
        }
        return LectureLibraryStore.formatDisplayDate(createdAt)
    }

    var hasAudio: Bool {
        Self.hasNonEmpty(audioFileName)
    }

    var hasSummary: Bool {
        Self.hasNonEmpty(summaryFileName)
    }

    var hasTranscript: Bool {
        Self.hasNonEmpty(transcriptFileName)
    }

    func applyingRetranscribe(
        localeIdentifier: String,
        modelID: String,
        transcriptFileName: String,
        updatedAt: Date
    ) -> LectureRecord {
        var updated = self
        updated.localeIdentifier = localeIdentifier
        updated.modelID = modelID
        updated.transcriptFileName = transcriptFileName
        updated.updatedAt = updatedAt
        return updated
    }

    private static func hasNonEmpty(_ value: String?) -> Bool {
        guard let value else { return false }
        return !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}

enum SpaceFilter: Equatable {
    case all
    case uncategorized
    case space(String)
}

enum LectureDateGroup: Int, CaseIterable {
    case today
    case yesterday
    case earlier

    var title: String {
        switch self {
        case .today: return "TODAY"
        case .yesterday: return "YESTERDAY"
        case .earlier: return "EARLIER"
        }
    }
}

final class LectureLibraryStore {
    static let libraryFileName = "library.json"

    private struct LibrarySnapshot: Codable {
        var version: Int
        var spaces: [SpaceRecord]
        var lectures: [LectureRecord]
    }

    private struct DiscoveredFile {
        let url: URL
        let name: String
        let createdAt: Date?
        let modifiedAt: Date
    }

    private struct StemGroup {
        var audio: [DiscoveredFile] = []
        var notes: [DiscoveredFile] = []
        var transcripts: [DiscoveredFile] = []
        var summaries: [DiscoveredFile] = []
    }

    let recordingsDirectory: URL
    private(set) var spaces: [SpaceRecord] = []
    private(set) var lectures: [LectureRecord] = []

    private var searchCache: [String: String] = [:]
    private var durationProbeGeneration = 0

    private static let currentSchemaVersion = 1
    private static let lectureStampRegex = try! NSRegularExpression(
        pattern: #"^(lecture-\d{4}-\d{2}-\d{2}_\d{2}-\d{2}-\d{2})(?:-\d+)?$"#
    )
    private static let stampFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = .current
        formatter.dateFormat = "'lecture-'yyyy-MM-dd_HH-mm-ss"
        return formatter
    }()
    private static let displayDateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        return formatter
    }()
    private static let isoFormatterWithFractional: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter
    }()
    private static let isoFormatterStandard: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        return formatter
    }()

    private var libraryURL: URL {
        recordingsDirectory.appendingPathComponent(Self.libraryFileName)
    }

    init(recordingsDirectory: URL = RecordingsStorageHelper.defaultRecordingsDirectory) {
        self.recordingsDirectory = recordingsDirectory
    }

    func loadAndReconcile() {
        let fm = FileManager.default
        if fm.fileExists(atPath: libraryURL.path) {
            if isRegularNonSymlinkFile(at: libraryURL),
               let snapshot = readSnapshot(from: libraryURL) {
                spaces = snapshot.spaces
                lectures = snapshot.lectures
            } else {
                backupCorruptLibraryFile()
                spaces = []
                lectures = []
            }
        } else {
            spaces = []
            lectures = []
        }

        let validSpaceIDs = Set(spaces.map(\.id))
        let groups = scanRecordingGroups()
        var reconciled: [LectureRecord] = []
        var claimedStems = Set<String>()
        var pendingDurationProbes: [(lectureID: String, audioFileName: String, url: URL)] = []

        for var record in lectures {
            if let spaceID = record.spaceID, !validSpaceIDs.contains(spaceID) {
                record.spaceID = nil
            }
            let groupKey = resolvedStem(for: record)
            if let group = groups[groupKey] {
                claimedStems.insert(groupKey)
                reconcileFilePointers(for: &record, using: group)
            } else {
                pruneMissingFilePointers(for: &record)
            }

            if hasAnyExistingLocalFile(record) || Self.hasPersistedDraftContent(record) {
                if record.durationSeconds <= 0,
                   let audioFileName = record.audioFileName,
                   let audioURL = url(forFileName: audioFileName),
                   Self.isNonEmptyFile(at: audioURL) {
                    pendingDurationProbes.append((lectureID: record.id, audioFileName: audioFileName, url: audioURL))
                }
                reconciled.append(record)
            }
        }

        for (stem, group) in groups {
            guard !claimedStems.contains(stem) else { continue }
            let audioFile = newestFile(in: group.audio)
            let notesFile = newestFile(in: group.notes)
            let transcriptFile = newestFile(in: group.transcripts)
            let summaryFile = newestFile(in: group.summaries)
            guard let anchorFile = audioFile ?? notesFile ?? transcriptFile ?? summaryFile else {
                continue
            }

            let createdAt = Self.parseLectureDate(fromStem: stem)
                ?? anchorFile.createdAt
                ?? anchorFile.modifiedAt
            let updatedAt = [audioFile, notesFile, transcriptFile, summaryFile]
                .compactMap { $0?.modifiedAt }
                .max() ?? createdAt

            if let audioFile, Self.isNonEmptyFile(at: audioFile.url) {
                pendingDurationProbes.append((lectureID: stem, audioFileName: audioFile.name, url: audioFile.url))
            }

            reconciled.append(LectureRecord(
                id: stem,
                title: "",
                spaceID: nil,
                createdAt: createdAt,
                updatedAt: updatedAt,
                durationSeconds: 0,
                audioFileName: audioFile?.name,
                notesFileName: notesFile?.name,
                transcriptFileName: transcriptFile?.name,
                summaryFileName: summaryFile?.name,
                obsidianNotePath: nil,
                localeIdentifier: nil,
                modelID: nil,
                templateID: nil
            ))
        }

        lectures = Self.sortLectures(reconciled)
        searchCache.removeAll()
        save()
        scheduleDurationProbes(pendingDurationProbes)
    }

    private func isRegularNonSymlinkFile(at url: URL) -> Bool {
        guard let values = try? url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey]),
              values.isSymbolicLink != true,
              values.isRegularFile == true else {
            return false
        }
        return true
    }

    func url(forFileName fileName: String?) -> URL? {
        guard let trimmed = fileName?.trimmingCharacters(in: .whitespacesAndNewlines),
              !trimmed.isEmpty,
              !trimmed.contains("/"),
              !trimmed.contains("\\"),
              !trimmed.contains("\0"),
              trimmed != ".",
              trimmed != "..",
              trimmed.unicodeScalars.allSatisfy({ !CharacterSet.controlCharacters.contains($0) }) else {
            return nil
        }
        let dirStandardized = recordingsDirectory.standardizedFileURL
        let candidate = dirStandardized.appendingPathComponent(trimmed).standardizedFileURL
        guard candidate.deletingLastPathComponent().path == dirStandardized.path else {
            return nil
        }
        return candidate
    }

    @discardableResult
    func createSpace(name: String, color: SpaceColor) -> SpaceRecord {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let record = SpaceRecord(
            id: UUID().uuidString,
            name: trimmed.isEmpty ? "Untitled Space" : trimmed,
            color: color,
            createdAt: Date()
        )
        spaces.append(record)
        save()
        return record
    }

    func renameSpace(id: String, name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              let index = spaces.firstIndex(where: { $0.id == id }) else {
            return
        }
        spaces[index].name = trimmed
        save()
    }

    func updateSpaceColor(id: String, color: SpaceColor) {
        guard let index = spaces.firstIndex(where: { $0.id == id }) else {
            return
        }
        spaces[index].color = color
        save()
    }

    func deleteSpace(id: String) {
        spaces.removeAll { $0.id == id }
        for index in lectures.indices where lectures[index].spaceID == id {
            lectures[index].spaceID = nil
        }
        save()
    }

    func lecture(id: String) -> LectureRecord? {
        lectures.first { $0.id == id }
    }

    func makeUniqueLectureStampID(now: Date = Date()) -> String {
        let base = Self.stampFormatter.string(from: now)
        if lecture(id: base) == nil {
            return base
        }
        var suffix = 2
        while lecture(id: "\(base)-\(suffix)") != nil {
            suffix += 1
        }
        return "\(base)-\(suffix)"
    }

    func upsertLecture(_ record: LectureRecord) {
        if let index = lectures.firstIndex(where: { $0.id == record.id }) {
            lectures[index] = record
        } else {
            lectures.append(record)
        }
        lectures = Self.sortLectures(lectures)
        invalidateSearchCache(forLectureID: record.id)
        save()
    }

    func assignLecture(id: String, toSpaceID spaceID: String?) {
        guard let index = lectures.firstIndex(where: { $0.id == id }) else {
            return
        }
        lectures[index].spaceID = spaceID
        lectures[index].updatedAt = Date()
        save()
    }

    func updateLectureTitle(id: String, title: String) {
        guard let index = lectures.firstIndex(where: { $0.id == id }) else {
            return
        }
        lectures[index].title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        lectures[index].updatedAt = Date()
        invalidateSearchCache(forLectureID: id)
        save()
    }

    func trashLecture(id: String) throws {
        guard let index = lectures.firstIndex(where: { $0.id == id }) else {
            return
        }
        let record = lectures[index]
        let fm = FileManager.default
        let resolvedDir = recordingsDirectory.resolvingSymlinksInPath().standardizedFileURL.path

        var candidateURLs: [URL] = []
        let allowedSlotChecks: [(String?, (String) -> Bool)] = [
            (record.audioFileName, { $0.hasSuffix(".m4a") }),
            (record.notesFileName, { $0.hasSuffix(".notes.txt") || $0.hasSuffix(".txt") }),
            (record.transcriptFileName, { $0.hasSuffix(".txt") }),
            (record.summaryFileName, { $0.hasSuffix(".md") }),
        ]
        for (fileName, isAllowedExtension) in allowedSlotChecks {
            guard let fileURL = url(forFileName: fileName) else { continue }
            let name = fileURL.lastPathComponent
            let lowered = name.lowercased()
            guard !name.hasPrefix("."),
                  !RecordingsStorageHelper.excludedLibraryFileNames.contains(lowered),
                  isAllowedExtension(lowered) else {
                continue
            }
            candidateURLs.append(fileURL)
        }

        let targetStem = resolvedStem(for: record)
        for relatedURL in RecordingsStorageHelper.relatedFiles(forStem: targetStem, in: recordingsDirectory) {
            let lowered = relatedURL.lastPathComponent.lowercased()
            if lowered.hasSuffix(".m4a")
                || lowered.hasSuffix(".txt")
                || lowered.hasSuffix(".md")
                || lowered.hasSuffix(".segments.json")
                || lowered.hasSuffix(".words.json") {
                candidateURLs.append(relatedURL)
            }
        }

        var seenPaths = Set<String>()
        var trashedPaths = Set<String>()
        var firstError: Error?
        for candidate in candidateURLs {
            // Never follow symlinks when trashing; skip symlink entries instead of trashing their targets.
            if let values = try? candidate.resourceValues(forKeys: [.isSymbolicLinkKey]),
               values.isSymbolicLink == true {
                continue
            }
            let resolved = candidate.resolvingSymlinksInPath().standardizedFileURL
            // Guard against ever trashing anything outside recordingsDirectory (e.g., Obsidian vault notes).
            guard resolved.deletingLastPathComponent().path == resolvedDir else {
                continue
            }
            guard seenPaths.insert(resolved.path).inserted else {
                continue
            }
            guard fm.fileExists(atPath: candidate.path) else {
                continue
            }
            do {
                try fm.trashItem(at: candidate, resultingItemURL: nil)
                trashedPaths.insert(resolved.path)
            } catch {
                if firstError == nil {
                    firstError = error
                }
            }
        }

        if let firstError {
            var updated = record
            func isTrashed(_ fileName: String?) -> Bool {
                guard let fileURL = url(forFileName: fileName) else { return false }
                return trashedPaths.contains(fileURL.resolvingSymlinksInPath().standardizedFileURL.path)
            }
            if isTrashed(updated.audioFileName) { updated.audioFileName = nil }
            if isTrashed(updated.notesFileName) { updated.notesFileName = nil }
            if isTrashed(updated.transcriptFileName) { updated.transcriptFileName = nil }
            if isTrashed(updated.summaryFileName) { updated.summaryFileName = nil }
            lectures[index] = updated
            invalidateSearchCache(forLectureID: id)
            save()
            throw firstError
        }

        lectures.remove(at: index)
        invalidateSearchCache(forLectureID: id)
        save()
    }

    func lectureCount(for filter: SpaceFilter) -> Int {
        switch filter {
        case .all:
            return lectures.count
        case .uncategorized:
            return lectures.reduce(0) { $0 + ($1.spaceID == nil ? 1 : 0) }
        case .space(let spaceID):
            return lectures.reduce(0) { $0 + ($1.spaceID == spaceID ? 1 : 0) }
        }
    }

    func filteredLectures(filter: SpaceFilter, query: String) -> [LectureRecord] {
        let spaceFiltered = lectures.filter { matches(filter: filter, lecture: $0) }
        let trimmedQuery = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedQuery.isEmpty else {
            return spaceFiltered
        }
        return spaceFiltered.filter {
            searchableText(for: $0).range(of: trimmedQuery, options: [.caseInsensitive, .diacriticInsensitive]) != nil
        }
    }

    func searchHits(filter: SpaceFilter, query: String) -> [LectureSearchHit] {
        filteredLectures(filter: filter, query: query).map { lecture in
            LectureSearchMatch.hit(
                for: lecture,
                query: query,
                notes: readNotes(for: lecture),
                summary: readSummary(for: lecture),
                transcript: readTranscript(for: lecture)
            )
        }
    }

    func groupedLectures(
        filter: SpaceFilter,
        query: String,
        now: Date = Date()
    ) -> [(group: LectureDateGroup, lectures: [LectureRecord])] {
        let calendar = Calendar.current
        let yesterday = calendar.date(byAdding: .day, value: -1, to: now)
        var buckets: [LectureDateGroup: [LectureRecord]] = [:]

        for lecture in filteredLectures(filter: filter, query: query) {
            let group: LectureDateGroup
            if calendar.isDate(lecture.createdAt, inSameDayAs: now) {
                group = .today
            } else if let yesterday, calendar.isDate(lecture.createdAt, inSameDayAs: yesterday) {
                group = .yesterday
            } else {
                group = .earlier
            }
            buckets[group, default: []].append(lecture)
        }

        return LectureDateGroup.allCases.compactMap { group in
            guard let items = buckets[group], !items.isEmpty else {
                return nil
            }
            return (group: group, lectures: items)
        }
    }

    func invalidateSearchCache(forLectureID id: String? = nil) {
        if let id {
            searchCache.removeValue(forKey: id)
        } else {
            searchCache.removeAll()
        }
    }

    func readNotes(for lecture: LectureRecord) -> String {
        readText(forFileName: lecture.notesFileName)
    }

    func readSummary(for lecture: LectureRecord) -> String {
        readText(forFileName: lecture.summaryFileName)
    }

    func readTranscript(for lecture: LectureRecord) -> String {
        readText(forFileName: lecture.transcriptFileName)
    }

    static func isLectureStampStem(_ stem: String) -> Bool {
        let range = NSRange(stem.startIndex..<stem.endIndex, in: stem)
        return lectureStampRegex.firstMatch(in: stem, range: range) != nil
    }

    static func formatDisplayDate(_ date: Date) -> String {
        displayDateFormatter.string(from: date)
    }

    private func readSnapshot(from fileURL: URL) -> LibrarySnapshot? {
        guard let data = try? Data(contentsOf: fileURL) else {
            return nil
        }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let container = try decoder.singleValueContainer()
            let raw = try container.decode(String.self)
            if let date = Self.isoFormatterWithFractional.date(from: raw)
                ?? Self.isoFormatterStandard.date(from: raw) {
                return date
            }
            throw DecodingError.dataCorruptedError(
                in: container,
                debugDescription: "Invalid ISO-8601 date string: \(raw)"
            )
        }
        return try? decoder.decode(LibrarySnapshot.self, from: data)
    }

    private func backupCorruptLibraryFile() {
        let fm = FileManager.default
        let stamp = Int(Date().timeIntervalSince1970)
        // Store backup as a hidden dotfile so RecordingsStorageHelper ignores it.
        let backupURL = recordingsDirectory.appendingPathComponent(".library.json.corrupt-\(stamp)")
        try? fm.moveItem(at: libraryURL, to: backupURL)
    }

    private func save() {
        let fm = FileManager.default
        try? fm.createDirectory(
            at: recordingsDirectory,
            withIntermediateDirectories: true,
            attributes: [.posixPermissions: 0o700]
        )

        let snapshot = LibrarySnapshot(
            version: Self.currentSchemaVersion,
            spaces: spaces,
            lectures: lectures
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601

        guard let data = try? encoder.encode(snapshot) else {
            return
        }
        try? data.write(to: libraryURL, options: .atomic)
        try? fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: libraryURL.path)
    }

    private func scanRecordingGroups() -> [String: StemGroup] {
        let keys: [URLResourceKey] = [.isDirectoryKey, .isRegularFileKey, .isSymbolicLinkKey, .creationDateKey, .contentModificationDateKey]
        guard let urls = try? FileManager.default.contentsOfDirectory(
            at: recordingsDirectory,
            includingPropertiesForKeys: keys,
            options: [.skipsHiddenFiles]
        ) else {
            return [:]
        }

        var groups: [String: StemGroup] = [:]
        for fileURL in urls {
            let name = fileURL.lastPathComponent
            let lowered = name.lowercased()
            if name.hasPrefix(".") || RecordingsStorageHelper.excludedLibraryFileNames.contains(lowered) {
                continue
            }
            let values = try? fileURL.resourceValues(forKeys: Set(keys))
            if values?.isDirectory == true || values?.isSymbolicLink == true || values?.isRegularFile != true {
                continue
            }

            let file = DiscoveredFile(
                url: fileURL,
                name: name,
                createdAt: values?.creationDate,
                modifiedAt: values?.contentModificationDate ?? .distantPast
            )
            let stem = RecordingsStorageHelper.stem(for: fileURL)

            if lowered.hasSuffix(".m4a") {
                groups[stem, default: StemGroup()].audio.append(file)
            } else if lowered.hasSuffix(".notes.txt") {
                groups[stem, default: StemGroup()].notes.append(file)
            } else if lowered.hasSuffix(".txt") {
                groups[stem, default: StemGroup()].transcripts.append(file)
            } else if lowered.hasSuffix(".md") {
                groups[stem, default: StemGroup()].summaries.append(file)
            }
        }
        return groups
    }

    private func resolvedStem(for record: LectureRecord) -> String {
        for fileName in [
            record.audioFileName,
            record.notesFileName,
            record.transcriptFileName,
            record.summaryFileName,
        ] {
            if let fileURL = url(forFileName: fileName) {
                return RecordingsStorageHelper.stem(for: fileURL)
            }
        }
        return record.id
    }

    private func reconcileFilePointers(for record: inout LectureRecord, using group: StemGroup) {
        if !localFileExists(record.audioFileName) {
            record.audioFileName = newestFile(in: group.audio)?.name
        }
        if !localFileExists(record.notesFileName) {
            record.notesFileName = newestFile(in: group.notes)?.name
        }
        if !localFileExists(record.transcriptFileName) {
            record.transcriptFileName = newestFile(in: group.transcripts)?.name
        }
        if !localFileExists(record.summaryFileName) {
            record.summaryFileName = newestFile(in: group.summaries)?.name
        }
    }

    private func pruneMissingFilePointers(for record: inout LectureRecord) {
        if !localFileExists(record.audioFileName) {
            record.audioFileName = nil
        }
        if !localFileExists(record.notesFileName) {
            record.notesFileName = nil
        }
        if !localFileExists(record.transcriptFileName) {
            record.transcriptFileName = nil
        }
        if !localFileExists(record.summaryFileName) {
            record.summaryFileName = nil
        }
    }

    private func localFileExists(_ fileName: String?) -> Bool {
        guard let fileURL = url(forFileName: fileName) else {
            return false
        }
        return isRegularNonSymlinkFile(at: fileURL)
    }

    private func hasAnyExistingLocalFile(_ record: LectureRecord) -> Bool {
        localFileExists(record.audioFileName)
            || localFileExists(record.notesFileName)
            || localFileExists(record.transcriptFileName)
            || localFileExists(record.summaryFileName)
    }

    private static func hasPersistedDraftContent(_ record: LectureRecord) -> Bool {
        !record.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private func newestFile(in files: [DiscoveredFile]) -> DiscoveredFile? {
        files.max { lhs, rhs in
            if lhs.modifiedAt != rhs.modifiedAt {
                return lhs.modifiedAt < rhs.modifiedAt
            }
            return lhs.name > rhs.name
        }
    }

    private func matches(filter: SpaceFilter, lecture: LectureRecord) -> Bool {
        switch filter {
        case .all:
            return true
        case .uncategorized:
            return lecture.spaceID == nil
        case .space(let spaceID):
            return lecture.spaceID == spaceID
        }
    }

    private func searchableText(for lecture: LectureRecord) -> String {
        if let cached = searchCache[lecture.id] {
            return cached
        }
        let combined = [
            lecture.title,
            lecture.displayTitle,
            readNotes(for: lecture),
            readSummary(for: lecture),
            readTranscript(for: lecture),
        ]
        .joined(separator: "\n")
        .lowercased()
        searchCache[lecture.id] = combined
        return combined
    }

    private func readText(forFileName fileName: String?) -> String {
        guard let fileURL = url(forFileName: fileName),
              isRegularNonSymlinkFile(at: fileURL) else {
            return ""
        }
        let maxTextBytes = 50 * 1024 * 1024
        if let size = try? fileURL.resourceValues(forKeys: [.fileSizeKey]).fileSize,
           size > maxTextBytes {
            return ""
        }
        guard let content = try? String(contentsOf: fileURL, encoding: .utf8) else {
            return ""
        }
        return content
    }

    private static func sortLectures(_ items: [LectureRecord]) -> [LectureRecord] {
        items.sorted { lhs, rhs in
            if lhs.createdAt != rhs.createdAt {
                return lhs.createdAt > rhs.createdAt
            }
            return lhs.id > rhs.id
        }
    }

    private static func parseLectureDate(fromStem stem: String) -> Date? {
        let nsRange = NSRange(stem.startIndex..<stem.endIndex, in: stem)
        guard let match = lectureStampRegex.firstMatch(in: stem, range: nsRange),
              match.numberOfRanges > 1,
              let range = Range(match.range(at: 1), in: stem) else {
            return nil
        }
        return stampFormatter.date(from: String(stem[range]))
    }

    private static func isNonEmptyFile(at fileURL: URL) -> Bool {
        guard let attrs = try? FileManager.default.attributesOfItem(atPath: fileURL.path),
              let fileSize = attrs[.size] as? NSNumber else {
            return false
        }
        return fileSize.int64Value > 0
    }

    private func scheduleDurationProbes(_ probes: [(lectureID: String, audioFileName: String, url: URL)]) {
        durationProbeGeneration += 1
        let generation = durationProbeGeneration
        guard !probes.isEmpty else { return }

        Task.detached(priority: .utility) { [weak self] in
            var discovered: [(lectureID: String, audioFileName: String, seconds: Double)] = []
            for probe in probes {
                let asset = AVURLAsset(url: probe.url)
                guard let duration = try? await asset.load(.duration) else {
                    continue
                }
                let seconds = CMTimeGetSeconds(duration)
                if seconds.isFinite && seconds > 0 {
                    discovered.append((lectureID: probe.lectureID, audioFileName: probe.audioFileName, seconds: seconds))
                }
            }
            guard !discovered.isEmpty else { return }
            let resolvedDurations = discovered
            await MainActor.run { [weak self] in
                guard let self, self.durationProbeGeneration == generation else { return }
                var changed = false
                for item in resolvedDurations {
                    guard let index = self.lectures.firstIndex(where: { $0.id == item.lectureID }),
                          self.lectures[index].durationSeconds <= 0,
                          self.lectures[index].audioFileName == item.audioFileName else {
                        continue
                    }
                    self.lectures[index].durationSeconds = item.seconds
                    changed = true
                }
                if changed {
                    self.save()
                }
            }
        }
    }
}
