import Foundation

private func fail(_ message: String, file: StaticString = #file, line: UInt = #line) -> Never {
    fputs("FAIL [\(file):\(line)]: \(message)\n", stderr)
    exit(1)
}

private func expect(_ condition: @autoclosure () -> Bool, _ message: String, file: StaticString = #file, line: UInt = #line) {
    if !condition() {
        fail(message, file: file, line: line)
    }
}

private func expectEqual<T: Equatable>(
    _ actual: T,
    _ expected: T,
    _ message: String,
    file: StaticString = #file,
    line: UInt = #line
) {
    if actual != expected {
        fail("\(message) (expected: \(expected), actual: \(actual))", file: file, line: line)
    }
}

private func makeTempDir(prefix: String) throws -> URL {
    let dir = FileManager.default.temporaryDirectory
        .appendingPathComponent("\(prefix)-\(UUID().uuidString)", isDirectory: true)
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    return dir
}

private func writeText(_ content: String, to url: URL, modifiedAt: Date? = nil) throws {
    try content.write(to: url, atomically: true, encoding: .utf8)
    if let modifiedAt {
        try FileManager.default.setAttributes([.modificationDate: modifiedAt], ofItemAtPath: url.path)
    }
}

private func writeBytes(_ bytes: [UInt8], to url: URL, modifiedAt: Date? = nil) throws {
    try Data(bytes).write(to: url, options: .atomic)
    if let modifiedAt {
        try FileManager.default.setAttributes([.modificationDate: modifiedAt], ofItemAtPath: url.path)
    }
}

private func testRoundTripSpacesAndLectures() throws {
    let dir = try makeTempDir(prefix: "ll-roundtrip")
    defer { try? FileManager.default.removeItem(at: dir) }

    let stem = "lecture-2026-12-19_10-30-00"
    let audioURL = dir.appendingPathComponent("\(stem).m4a")
    let notesURL = dir.appendingPathComponent("\(stem).notes.txt")
    try writeBytes([0x01, 0x02, 0x03], to: audioURL)
    try writeText("Key formula: E = mc^2", to: notesURL)

    let store = LectureLibraryStore(recordingsDirectory: dir)
    let space = store.createSpace(name: "Physics 101", color: .purple)

    let created = Date(timeIntervalSince1970: 1_766_140_200)
    let record = LectureRecord(
        id: stem,
        title: "Special Relativity",
        spaceID: space.id,
        createdAt: created,
        updatedAt: created,
        durationSeconds: 42.5,
        audioFileName: "\(stem).m4a",
        notesFileName: "\(stem).notes.txt",
        transcriptFileName: nil,
        summaryFileName: nil,
        obsidianNotePath: "/fake/vault/relativity.md",
        localeIdentifier: "en_US",
        modelID: "whisper-large",
        templateID: TemplateStore.defaultTemplateID
    )
    store.upsertLecture(record)

    let reloaded = LectureLibraryStore(recordingsDirectory: dir)
    reloaded.loadAndReconcile()

    expectEqual(reloaded.spaces.count, 1, "spaces should persist across reload")
    expectEqual(reloaded.spaces[0].id, space.id, "space id should persist")
    expectEqual(reloaded.spaces[0].name, "Physics 101", "space name should persist")
    expectEqual(reloaded.spaces[0].color, .purple, "space color should persist")

    expectEqual(reloaded.lectures.count, 1, "lectures should persist across reload")
    let got = reloaded.lectures[0]
    expectEqual(got.id, stem, "lecture id should persist")
    expectEqual(got.title, "Special Relativity", "lecture title should persist")
    expectEqual(got.displayTitle, "Special Relativity", "displayTitle should use trimmed title")
    expectEqual(got.spaceID, space.id, "spaceID should persist")
    expectEqual(got.durationSeconds, 42.5, "durationSeconds should persist")
    expectEqual(got.obsidianNotePath, "/fake/vault/relativity.md", "obsidianNotePath should persist")
    expectEqual(got.localeIdentifier, "en_US", "localeIdentifier should persist")
    expectEqual(got.modelID, "whisper-large", "modelID should persist")
    expectEqual(got.templateID, TemplateStore.defaultTemplateID, "templateID should persist")
    expect(got.hasAudio, "hasAudio should be true")
    expect(!got.hasSummary, "hasSummary should be false")
    expect(!got.hasTranscript, "hasTranscript should be false")

    print("PASS: round-trip spaces & lectures")
}

private func testCorruptJSONRecovery() throws {
    let dir = try makeTempDir(prefix: "ll-corrupt")
    defer { try? FileManager.default.removeItem(at: dir) }

    let stem = "lecture-2026-12-18_09-00-00"
    try writeBytes([0x00, 0x11, 0x22], to: dir.appendingPathComponent("\(stem).m4a"))
    try writeText("{ not valid json !!!", to: dir.appendingPathComponent(LectureLibraryStore.libraryFileName))

    let store = LectureLibraryStore(recordingsDirectory: dir)
    store.loadAndReconcile()

    expectEqual(store.spaces.count, 0, "corrupt JSON should reset spaces cleanly")
    expectEqual(store.lectures.count, 1, "corrupt JSON recovery should re-scan recordings")
    expectEqual(store.lectures[0].id, stem, "re-scanned stem should match")

    // Subsequent reload should now succeed cleanly from the newly written library.json.
    let second = LectureLibraryStore(recordingsDirectory: dir)
    second.loadAndReconcile()
    expectEqual(second.lectures.count, 1, "rewritten library.json should reload cleanly")

    print("PASS: corrupt JSON recovery")
}

private func testAutoImportSidecarsAndPreserveMetadata() throws {
    let dir = try makeTempDir(prefix: "ll-import")
    defer { try? FileManager.default.removeItem(at: dir) }

    let stem = "lecture-2026-12-17_14-15-16"
    let t1 = Date(timeIntervalSince1970: 1_765_900_000)
    let t2 = t1.addingTimeInterval(600)
    let t3 = t2.addingTimeInterval(600)

    try writeBytes([0xAA, 0xBB], to: dir.appendingPathComponent("\(stem).m4a"), modifiedAt: t1)
    try writeText("scratch notes here", to: dir.appendingPathComponent("\(stem).notes.txt"), modifiedAt: t3)
    try writeText("older transcript", to: dir.appendingPathComponent("\(stem).txt"), modifiedAt: t1)
    try writeText("newer transcript", to: dir.appendingPathComponent("\(stem).whisper.txt"), modifiedAt: t2)
    try writeText("older summary", to: dir.appendingPathComponent("\(stem).old.md"), modifiedAt: t1)
    try writeText("newer summary", to: dir.appendingPathComponent("\(stem).md"), modifiedAt: t2)

    // Add a second stem whose files will later be removed to verify pruning.
    let goneStem = "lecture-2026-12-16_08-00-00"
    try writeBytes([0xCC], to: dir.appendingPathComponent("\(goneStem).m4a"), modifiedAt: t1)

    let store = LectureLibraryStore(recordingsDirectory: dir)
    store.loadAndReconcile()

    expectEqual(store.lectures.count, 2, "should auto-import both stems")
    guard let imported = store.lecture(id: stem) else {
        fail("expected stem \(stem) to be imported")
    }
    expectEqual(imported.audioFileName, "\(stem).m4a", "audio filename should match")
    expectEqual(imported.notesFileName, "\(stem).notes.txt", "notes filename should pick .notes.txt")
    expectEqual(imported.transcriptFileName, "\(stem).whisper.txt", "transcript should pick newest .txt excluding .notes.txt")
    expectEqual(imported.summaryFileName, "\(stem).md", "summary should pick newest .md")
    expectEqual(imported.durationSeconds, 0, "invalid/tiny audio duration should safely fall back to 0")
    expect(!imported.displayTitle.isEmpty, "displayTitle should fall back cleanly when title is empty")

    let expectedDate = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute, .second], from: imported.createdAt)
    expectEqual(expectedDate.year, 2026, "parsed year should be 2026")
    expectEqual(expectedDate.month, 12, "parsed month should be 12")
    expectEqual(expectedDate.day, 17, "parsed day should be 17")
    expectEqual(expectedDate.hour, 14, "parsed hour should be 14")
    expectEqual(expectedDate.minute, 15, "parsed minute should be 15")
    expectEqual(expectedDate.second, 16, "parsed second should be 16")

    // Customize metadata and remove the second stem's files.
    let bioSpace = store.createSpace(name: "Biology", color: .green)
    store.updateLectureTitle(id: stem, title: "Cell Signaling")
    store.assignLecture(id: stem, toSpaceID: bioSpace.id)
    var updated = store.lecture(id: stem)!
    updated.obsidianNotePath = "/vault/cell-signaling.md"
    store.upsertLecture(updated)

    try FileManager.default.removeItem(at: dir.appendingPathComponent("\(goneStem).m4a"))

    let reloaded = LectureLibraryStore(recordingsDirectory: dir)
    reloaded.loadAndReconcile()
    expectEqual(reloaded.lectures.count, 1, "entry with all local files missing should be pruned")
    let preserved = reloaded.lectures[0]
    expectEqual(preserved.title, "Cell Signaling", "title should be preserved on re-reconcile")
    expectEqual(preserved.spaceID, bioSpace.id, "spaceID should be preserved on re-reconcile")
    expectEqual(preserved.obsidianNotePath, "/vault/cell-signaling.md", "obsidianNotePath should be preserved on re-reconcile")

    print("PASS: auto-import sidecars, metadata preservation & pruning")
}

private func testSpaceCRUDAndNonDestructiveDelete() throws {
    let dir = try makeTempDir(prefix: "ll-spaces")
    defer { try? FileManager.default.removeItem(at: dir) }

    let stem = "lecture-2026-12-19_12-00-00"
    let audioURL = dir.appendingPathComponent("\(stem).m4a")
    try writeBytes([0x01], to: audioURL)

    let store = LectureLibraryStore(recordingsDirectory: dir)
    store.loadAndReconcile()

    let space = store.createSpace(name: "Chemistry", color: .blue)
    store.renameSpace(id: space.id, name: "Organic Chem")
    store.updateSpaceColor(id: space.id, color: .orange)
    store.assignLecture(id: stem, toSpaceID: space.id)

    expectEqual(store.spaces[0].name, "Organic Chem", "renameSpace should update name")
    expectEqual(store.spaces[0].color, .orange, "updateSpaceColor should update color")
    expectEqual(store.lectureCount(for: .all), 1, "all count should be 1")
    expectEqual(store.lectureCount(for: .space(space.id)), 1, "space count should be 1")
    expectEqual(store.lectureCount(for: .uncategorized), 0, "uncategorized count should be 0")

    store.deleteSpace(id: space.id)
    expectEqual(store.spaces.count, 0, "deleteSpace should remove space")
    expectEqual(store.lecture(id: stem)?.spaceID, nil, "deleteSpace should clear spaceID on lectures")
    expectEqual(store.lectureCount(for: .uncategorized), 1, "lecture should now be uncategorized")
    expect(FileManager.default.fileExists(atPath: audioURL.path), "deleteSpace must never delete files")

    print("PASS: space CRUD & non-destructive delete")
}

private func testFullTextSearchCacheAndGrouping() throws {
    let dir = try makeTempDir(prefix: "ll-search")
    defer { try? FileManager.default.removeItem(at: dir) }

    let now = Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 20, hour: 15, minute: 0))!
    let yesterday = Calendar.current.date(byAdding: .day, value: -1, to: now)!
    let earlier = Calendar.current.date(byAdding: .day, value: -5, to: now)!

    let s1 = "lecture-2026-12-20_11-00-00"
    let s2 = "lecture-2026-12-19_11-00-00"
    let s3 = "lecture-2026-12-15_11-00-00"

    let s1Notes = dir.appendingPathComponent("\(s1).notes.txt")
    try writeBytes([1], to: dir.appendingPathComponent("\(s1).m4a"))
    try writeText("initial note alpha", to: s1Notes)
    try writeBytes([1], to: dir.appendingPathComponent("\(s2).m4a"))
    try writeText("Summary mentions Mitochondria powerhouse", to: dir.appendingPathComponent("\(s2).md"))
    try writeBytes([1], to: dir.appendingPathComponent("\(s3).m4a"))
    try writeText("Transcript discusses Quantum Entanglement", to: dir.appendingPathComponent("\(s3).txt"))

    let store = LectureLibraryStore(recordingsDirectory: dir)
    store.upsertLecture(LectureRecord(
        id: s1, title: "Neuroscience Overview", spaceID: nil,
        createdAt: now, updatedAt: now, durationSeconds: 10,
        audioFileName: "\(s1).m4a", notesFileName: "\(s1).notes.txt",
        transcriptFileName: nil, summaryFileName: nil
    ))
    store.upsertLecture(LectureRecord(
        id: s2, title: "Bioenergetics", spaceID: nil,
        createdAt: yesterday, updatedAt: yesterday, durationSeconds: 10,
        audioFileName: "\(s2).m4a", notesFileName: nil,
        transcriptFileName: nil, summaryFileName: "\(s2).md"
    ))
    store.upsertLecture(LectureRecord(
        id: s3, title: "Modern Physics", spaceID: nil,
        createdAt: earlier, updatedAt: earlier, durationSeconds: 10,
        audioFileName: "\(s3).m4a", notesFileName: nil,
        transcriptFileName: "\(s3).txt", summaryFileName: nil
    ))

    expectEqual(store.filteredLectures(filter: .all, query: "neuroscience").map(\.id), [s1], "search should match title")
    expectEqual(store.filteredLectures(filter: .all, query: "ALPHA").map(\.id), [s1], "search should match notes case-insensitively")
    expectEqual(store.filteredLectures(filter: .all, query: "mitochondria").map(\.id), [s2], "search should match summary")
    expectEqual(store.filteredLectures(filter: .all, query: "entanglement").map(\.id), [s3], "search should match transcript")

    // Modify notes on disk: cached search should still see old text until invalidated.
    try writeText("updated note omega", to: s1Notes)
    expectEqual(store.filteredLectures(filter: .all, query: "omega").count, 0, "search cache should serve cached value before invalidation")
    store.invalidateSearchCache(forLectureID: s1)
    expectEqual(store.filteredLectures(filter: .all, query: "omega").map(\.id), [s1], "search should reflect updated disk content after invalidation")

    let groups = store.groupedLectures(filter: .all, query: "", now: now)
    expectEqual(groups.map(\.group), [.today, .yesterday, .earlier], "groupedLectures should bucket into TODAY/YESTERDAY/EARLIER")
    expectEqual(groups[0].lectures.map(\.id), [s1], "TODAY bucket")
    expectEqual(groups[1].lectures.map(\.id), [s2], "YESTERDAY bucket")
    expectEqual(groups[2].lectures.map(\.id), [s3], "EARLIER bucket")

    print("PASS: full-text search, cache invalidation & date grouping")
}

private func testTrashLecturePreservesObsidianNote() throws {
    let dir = try makeTempDir(prefix: "ll-trash")
    let vaultDir = try makeTempDir(prefix: "ll-vault")
    defer {
        try? FileManager.default.removeItem(at: dir)
        try? FileManager.default.removeItem(at: vaultDir)
    }

    let stem = "lecture-2026-12-19_16-00-00"
    let audioURL = dir.appendingPathComponent("\(stem).m4a")
    let notesURL = dir.appendingPathComponent("\(stem).notes.txt")
    let txURL = dir.appendingPathComponent("\(stem).txt")
    let extraTxURL = dir.appendingPathComponent("\(stem).alt.txt")
    let mdURL = dir.appendingPathComponent("\(stem).md")
    let otherAudioURL = dir.appendingPathComponent("lecture-2026-12-19_17-00-00.m4a")
    let obsidianURL = vaultDir.appendingPathComponent("Saved Lecture.md")

    try writeBytes([1, 2], to: audioURL)
    try writeText("notes", to: notesURL)
    try writeText("transcript", to: txURL)
    try writeText("extra transcript", to: extraTxURL)
    try writeText("summary", to: mdURL)
    try writeBytes([3, 4], to: otherAudioURL)
    try writeText("# Keep me", to: obsidianURL)

    let store = LectureLibraryStore(recordingsDirectory: dir)
    store.loadAndReconcile()
    var record = store.lecture(id: stem)!
    record.obsidianNotePath = obsidianURL.path
    store.upsertLecture(record)

    try store.trashLecture(id: stem)

    let fm = FileManager.default
    expect(!fm.fileExists(atPath: audioURL.path), "audio should be trashed")
    expect(!fm.fileExists(atPath: notesURL.path), "notes should be trashed")
    expect(!fm.fileExists(atPath: txURL.path), "transcript should be trashed")
    expect(!fm.fileExists(atPath: extraTxURL.path), "extra stem-matching .txt should be trashed")
    expect(!fm.fileExists(atPath: mdURL.path), "summary .md should be trashed")
    expect(fm.fileExists(atPath: otherAudioURL.path), "other lecture audio should remain")
    expect(fm.fileExists(atPath: obsidianURL.path), "external Obsidian vault note must remain untouched")
    expectEqual(store.lecture(id: stem), nil, "trashed lecture should be removed from store")

    print("PASS: trashLecture moves local sidecars & preserves Obsidian note")
}

private func testTitledDraftSurvivesReloadWithoutSidecarFiles() throws {
    let dir = try makeTempDir(prefix: "ll-draft")
    defer { try? FileManager.default.removeItem(at: dir) }

    let store = LectureLibraryStore(recordingsDirectory: dir)
    let stamp = store.makeUniqueLectureStampID(now: Date(timeIntervalSince1970: 1_766_200_000))
    expect(LectureLibraryStore.isLectureStampStem(stamp), "draft id uses the lecture stamp format")
    store.upsertLecture(LectureRecord(
        id: stamp,
        title: "Draft lecture title",
        spaceID: nil,
        createdAt: Date(),
        updatedAt: Date(),
        durationSeconds: 0,
        audioFileName: nil,
        notesFileName: nil,
        transcriptFileName: nil,
        summaryFileName: nil
    ))

    let reloaded = LectureLibraryStore(recordingsDirectory: dir)
    reloaded.loadAndReconcile()
    expectEqual(reloaded.lectures.count, 1, "titled draft without sidecar files should survive reload")
    expectEqual(reloaded.lectures[0].title, "Draft lecture title", "draft title should persist")
    expectEqual(
        reloaded.filteredLectures(filter: .all, query: "Draft lecture").map(\.id),
        [stamp],
        "search should find a persisted draft title"
    )

    print("PASS: titled draft survives reload")
}

private func testRecordingsStorageHelperExcludesLibraryJSON() throws {
    let dir = try makeTempDir(prefix: "ll-helper")
    defer { try? FileManager.default.removeItem(at: dir) }

    let oldDate = Date().addingTimeInterval(-40 * 86400)
    let oldAudio = dir.appendingPathComponent("lecture-2026-10-01_10-00-00.m4a")
    let libFile = dir.appendingPathComponent("library.json")
    let libTmpFile = dir.appendingPathComponent("library.json.tmp")

    try writeBytes([1, 2, 3, 4], to: oldAudio, modifiedAt: oldDate)
    try writeText("{\"version\":1}", to: libFile, modifiedAt: oldDate)
    try writeText("tmp", to: libTmpFile, modifiedAt: oldDate)

    let stats = RecordingsStorageHelper.stats(in: dir)
    expectEqual(stats.fileCount, 1, "stats should exclude library.json and library.json.tmp")
    expectEqual(stats.totalBytes, 4, "stats bytes should exclude library.json and library.json.tmp")

    let toRecycleOlder = RecordingsStorageHelper.filesToRecycle(
        in: dir,
        policy: .olderThan30Days,
        activeRecordingURL: nil
    )
    expectEqual(
        toRecycleOlder.map(\.lastPathComponent),
        [oldAudio.lastPathComponent],
        "filesToRecycle(.olderThan30Days) must exclude library.json and library.json.tmp"
    )

    let latestAudio = dir.appendingPathComponent("lecture-2026-12-20_10-00-00.m4a")
    try writeBytes([5, 6], to: latestAudio, modifiedAt: Date())

    let toRecycleAllExceptLatest = RecordingsStorageHelper.filesToRecycle(
        in: dir,
        policy: .allExceptLatest,
        activeRecordingURL: nil
    )
    expectEqual(
        toRecycleAllExceptLatest.map(\.lastPathComponent),
        [oldAudio.lastPathComponent],
        "filesToRecycle(.allExceptLatest) must exclude library.json and library.json.tmp"
    )

    print("PASS: RecordingsStorageHelper excludes library.json & library.json.tmp")
}

private func testSameSecondDisambiguatedStemsReconcileAndTrash() throws {
    let dir = try makeTempDir(prefix: "ll-disambig")
    defer { try? FileManager.default.removeItem(at: dir) }

    let stem1 = "lecture-2026-12-30_01-00-00"
    let stem2 = "lecture-2026-12-30_01-00-00-2"

    let audio1 = dir.appendingPathComponent("\(stem1).m4a")
    let notes1 = dir.appendingPathComponent("\(stem1).notes.txt")
    let segs1 = dir.appendingPathComponent("\(stem1).txt.segments.json")
    let audio2 = dir.appendingPathComponent("\(stem2).m4a")
    let notes2 = dir.appendingPathComponent("\(stem2).notes.txt")
    let segs2 = dir.appendingPathComponent("\(stem2).txt.segments.json")

    try writeBytes([0x01], to: audio1)
    try writeText("first notes", to: notes1)
    try writeText("[]", to: segs1)
    try writeBytes([0x02], to: audio2)
    try writeText("second notes", to: notes2)
    try writeText("[]", to: segs2)

    expectEqual(RecordingsStorageHelper.stem(for: audio1), stem1, "stem1 audio preserves base stem")
    expectEqual(RecordingsStorageHelper.stem(for: audio2), stem2, "stem2 audio preserves -2 suffix")
    expectEqual(RecordingsStorageHelper.stem(for: notes2), stem2, "stem2 notes preserves -2 suffix")
    expectEqual(RecordingsStorageHelper.stem(for: segs2), stem2, "stem2 segments preserves -2 suffix")

    let store = LectureLibraryStore(recordingsDirectory: dir)
    store.loadAndReconcile()
    expectEqual(store.lectures.count, 2, "loadAndReconcile preserves both base and -2 same-second lectures")
    expectEqual(store.lecture(id: stem1)?.notesFileName, "\(stem1).notes.txt", "base lecture keeps its notes")
    expectEqual(store.lecture(id: stem2)?.notesFileName, "\(stem2).notes.txt", "-2 lecture keeps its notes")

    try store.trashLecture(id: stem2)
    let fm = FileManager.default
    expect(!fm.fileExists(atPath: audio2.path), "-2 audio should be trashed")
    expect(!fm.fileExists(atPath: notes2.path), "-2 notes should be trashed")
    expect(!fm.fileExists(atPath: segs2.path), "-2 segments should be trashed")
    expect(fm.fileExists(atPath: audio1.path), "base audio must NOT be trashed when trashing -2 lecture")
    expect(fm.fileExists(atPath: notes1.path), "base notes must NOT be trashed when trashing -2 lecture")
    expect(fm.fileExists(atPath: segs1.path), "base segments must NOT be trashed when trashing -2 lecture")
    expect(store.lecture(id: stem1) != nil, "base lecture remains in store")
    expect(store.lecture(id: stem2) == nil, "-2 lecture removed from store")

    print("PASS: same-second disambiguated -2 stems reconcile and trash independently")
}

@main
struct LectureLibraryStoreTests {
    static func main() throws {
        try testRoundTripSpacesAndLectures()
        try testCorruptJSONRecovery()
        try testAutoImportSidecarsAndPreserveMetadata()
        try testSpaceCRUDAndNonDestructiveDelete()
        try testFullTextSearchCacheAndGrouping()
        try testTrashLecturePreservesObsidianNote()
        try testTitledDraftSurvivesReloadWithoutSidecarFiles()
        try testRecordingsStorageHelperExcludesLibraryJSON()
        try testSameSecondDisambiguatedStemsReconcileAndTrash()
        print("ALL 9 TESTS PASSED")
    }
}
