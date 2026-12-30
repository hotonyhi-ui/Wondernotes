import AppKit
import Foundation
import PDFKit

@main
struct LectureDocumentExporterTests {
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

    private static func expectEqual<T: Equatable>(_ actual: T, _ expected: T, _ message: String, line: Int = #line) {
        if actual == expected {
            passed += 1
        } else {
            failed += 1
            fputs("FAIL (line \(line)): \(message) — expected \(expected), got \(actual)\n", stderr)
        }
    }

    @MainActor
    static func main() {
        _ = NSApplication.shared

        runFileNameTests()
        runPayloadAndOptionsTests()
        runAttributedDocumentTests()
        runPDFExportTests()
        runDOCXExportTests()
        runCombinedAndSeparateWriteTests()
        runSheetRenderingTests()
        runAuditRegressionTests()

        if failed > 0 {
            fputs("FAILED: \(failed) failed, \(passed) passed\n", stderr)
            exit(1)
        }
        print("OK: all \(passed) assertions passed")
    }

    private static func samplePayload(includeSummary: Bool = true, longTranscript: Bool = false) -> LectureExportPayload {
        let longBody = longTranscript
            ? (1...90).map { "Segment \($0): Gradient descent converges under smoothness and convexity assumptions when step size is bounded." }.joined(separator: "\n")
            : "Today we analyze how gradient descent behaves on quadratic losses and why feature scaling keeps step sizes balanced."

        let segments: [TranscriptTimedSegment] = [
            TranscriptTimedSegment(start: 14, end: 28, text: "Welcome to CS 229 lecture four on gradient descent."),
            TranscriptTimedSegment(start: 754, end: 780, text: "Batch versus stochastic updates trade variance for speed."),
        ]

        return LectureExportPayload(
            title: "CS 229: Lecture 04 / Gradient Descent?",
            spaceName: "Machine Learning",
            date: Date(timeIntervalSince1970: 1_766_200_000),
            durationSeconds: 2538,
            notesMarkdown: """
            ---
            course: CS 229
            ---
            # Update Rule
            Key idea: **gradient** *descent* with ==🟢learning rate== and `alpha`.
            - [x] Derive convergence proof
            - [ ] Complete Problem Set 2
            > [!tip] Feature Scaling
            > Normalize inputs for faster convergence.
            %%secret draft note%%
            [02:15] Remember stability bound 2/L.
            """,
            summaryMarkdown: includeSummary
                ? "/Users/example/Documents/Sample Vault/Lecture 4.md\n\n## Key Takeaways\n- Oscillates when alpha > 2/L\n- Use stochastic updates for large datasets [12:34]"
                : "",
            transcriptText: longBody,
            timedTranscriptSegments: longTranscript ? nil : segments
        )
    }

    private static func runFileNameTests() {
        expectEqual(
            LectureDocumentExporter.sanitizeFileName("CS 229: Lecture 04 / Gradient*"),
            "CS 229 Lecture 04 Gradient",
            "sanitizeFileName strips invalid path characters"
        )
        expectEqual(
            LectureDocumentExporter.sanitizeFileName("///...   "),
            "Lecture",
            "sanitizeFileName falls back cleanly on empty result"
        )
        expectEqual(LectureDocumentExporter.formatDuration(2538), "42:18", "formatDuration MM:SS")
        expectEqual(LectureDocumentExporter.formatDuration(3661), "1:01:01", "formatDuration H:MM:SS")

        let payload = samplePayload()
        var opts = LectureExportOptions.defaultOptions(for: payload)
        expectEqual(
            LectureDocumentExporter.suggestedFileName(payload: payload, options: opts),
            "CS 229 Lecture 04 Gradient Descent.pdf",
            "combined PDF filename"
        )
        opts.format = .docx
        expectEqual(
            LectureDocumentExporter.suggestedFileName(payload: payload, options: opts, singleSection: .summary),
            "CS 229 Lecture 04 Gradient Descent - Summary.docx",
            "single section DOCX filename"
        )
    }

    private static func runPayloadAndOptionsTests() {
        let full = samplePayload(includeSummary: true)
        expect(full.hasContent(for: .notes), "notes available")
        expect(full.hasContent(for: .summary), "summary available")
        expect(full.hasContent(for: .transcript), "transcript available")
        expect(full.badgeText(for: .notes).contains("word"), "notes badge shows word count")
        expectEqual(full.badgeText(for: .summary), "Ready", "summary badge shows Ready")
        expectEqual(full.badgeText(for: .transcript), "42:18", "transcript badge shows duration")

        let emptySummary = samplePayload(includeSummary: false)
        expect(!emptySummary.hasContent(for: .summary), "empty summary unavailable")
        expectEqual(emptySummary.badgeText(for: .summary), "Empty", "empty summary badge")

        var opts = LectureExportOptions.defaultOptions(for: emptySummary)
        expect(!opts.includeSummary, "default options uncheck empty summary")
        opts.includeSummary = true // Should still be filtered out because empty
        expectEqual(
            opts.selectedAvailableSections(for: emptySummary),
            [.notes, .transcript],
            "selectedAvailableSections skips empty sections"
        )

        var placeholderPayload = emptySummary
        placeholderPayload.transcriptText = "Start a recording while the lecture plays."
        placeholderPayload.timedTranscriptSegments = nil
        expect(!placeholderPayload.hasContent(for: .transcript), "placeholder transcript treated as empty")
    }

    private static func runAttributedDocumentTests() {
        let payload = samplePayload()
        let optsWithTS = LectureExportOptions.defaultOptions(for: payload)
        let attr = LectureDocumentExporter.buildAttributedDocument(
            payload: payload,
            sections: [.notes, .summary, .transcript],
            options: optsWithTS
        )
        let text = attr.string

        expect(text.contains("CS 229: Lecture 04 / Gradient Descent?"), "includes title")
        expect(text.contains("Machine Learning"), "includes space name")
        expect(text.contains("1. My Notes"), "numbers section 1")
        expect(text.contains("2. AI Summary"), "numbers section 2")
        expect(text.contains("3. Transcript"), "numbers section 3")
        expect(!text.contains("course: CS 229"), "strips YAML frontmatter")
        expect(!text.contains("secret draft note"), "strips inline Obsidian comment")
        expect(!text.contains("/Users/example/Documents/Sample Vault/Lecture 4.md"), "strips vault-path header from summary")
        expect(text.contains("learning rate"), "keeps highlight body text")
        expect(!text.contains("🟢"), "strips raw highlight emoji prefix")
        expect(text.contains("☑"), "renders checked task checkbox")
        expect(text.contains("☐"), "renders unchecked task checkbox")
        expect(text.contains("[02:15]"), "includes inline note timestamp when enabled")
        expect(text.contains("[12:34]"), "includes summary timestamp when enabled")
        expect(text.contains("[00:14]"), "includes timed transcript timestamp when enabled")
        expect(text.contains("Today we analyze how gradient descent behaves"), "timestamped export keeps the full transcript body")
        expect(text.contains("Welcome to CS 229 lecture four"), "timestamped export still includes timed segment text")

        // Verify print-safe light ink (not white/dark-mode dynamic labelColor)
        if let firstColor = attr.attribute(.foregroundColor, at: 0, effectiveRange: nil) as? NSColor,
           let rgb = firstColor.usingColorSpace(.sRGB) {
            expect(rgb.redComponent < 0.2 && rgb.greenComponent < 0.2 && rgb.blueComponent < 0.25, "title uses dark print-safe ink")
        } else {
            expect(false, "title missing sRGB foreground color")
        }

        // Verify timestamps omitted when disabled
        var optsNoTS = optsWithTS
        optsNoTS.includeTimestamps = false
        optsNoTS.includeHeaderMetadata = false
        let attrNoTS = LectureDocumentExporter.buildAttributedDocument(
            payload: payload,
            sections: [.notes, .summary, .transcript],
            options: optsNoTS
        )
        let textNoTS = attrNoTS.string
        expect(!textNoTS.contains("[02:15]"), "omits note timestamp when disabled")
        expect(!textNoTS.contains("[12:34]"), "omits summary timestamp when disabled")
        expect(!textNoTS.contains("[00:14]"), "omits transcript timestamp when disabled")
        expect(!textNoTS.contains("Machine Learning"), "omits header metadata when disabled")
    }

    private static func runPDFExportTests() {
        let singlePayload = samplePayload(includeSummary: true, longTranscript: false)
        var opts = LectureExportOptions.defaultOptions(for: singlePayload)
        opts.format = .pdf

        do {
            let artifacts = try LectureDocumentExporter.exportDocuments(payload: singlePayload, options: opts)
            expectEqual(artifacts.count, 1, "combined PDF emits 1 artifact")
            let data = artifacts[0].data
            expect(data.prefix(4) == Data("%PDF".utf8), "PDF starts with %PDF magic")

            guard let pdf = PDFDocument(data: data) else {
                expect(false, "PDFDocument failed to parse exported PDF")
                return
            }
            expect(pdf.pageCount >= 1, "PDF has at least 1 page")
            let extracted = (0..<pdf.pageCount).compactMap { pdf.page(at: $0)?.string }.joined(separator: "\n")
            expect(extracted.contains("My Notes"), "PDF contains My Notes")
            expect(extracted.contains("AI Summary"), "PDF contains AI Summary")
            expect(extracted.contains("Transcript"), "PDF contains Transcript")
            expect(extracted.contains("Page 1 of"), "PDF footer contains page counter")
        } catch {
            expect(false, "single PDF export threw: \(error)")
        }

        // Multi-page pagination check
        let longPayload = samplePayload(includeSummary: true, longTranscript: true)
        do {
            let artifacts = try LectureDocumentExporter.exportDocuments(payload: longPayload, options: opts)
            if let pdf = PDFDocument(data: artifacts[0].data) {
                expect(pdf.pageCount >= 2, "long transcript paginates to multiple PDF pages (got \(pdf.pageCount))")
            } else {
                expect(false, "PDFDocument failed to parse multi-page PDF")
            }
        } catch {
            expect(false, "multi-page PDF export threw: \(error)")
        }
    }

    private static func runDOCXExportTests() {
        let payload = samplePayload()
        var opts = LectureExportOptions.defaultOptions(for: payload)
        opts.format = .docx

        do {
            let artifacts = try LectureDocumentExporter.exportDocuments(payload: payload, options: opts)
            expectEqual(artifacts.count, 1, "combined DOCX emits 1 artifact")
            let data = artifacts[0].data
            expect(data.count > 100 && data[0] == 0x50 && data[1] == 0x4B, "DOCX starts with PK ZIP magic bytes")

            // Round-trip parse via native AppKit officeOpenXML reader
            let parsed = try NSAttributedString(
                data: data,
                options: [.documentType: NSAttributedString.DocumentType.officeOpenXML],
                documentAttributes: nil
            )
            let roundTripped = parsed.string
            expect(roundTripped.contains("My Notes"), "DOCX round-trip contains My Notes")
            expect(roundTripped.contains("AI Summary"), "DOCX round-trip contains AI Summary")
            expect(roundTripped.contains("Transcript"), "DOCX round-trip contains Transcript")
            expect(roundTripped.contains("learning rate"), "DOCX round-trip contains highlight text")
        } catch {
            expect(false, "DOCX export/round-trip threw: \(error)")
        }
    }

    private static func runCombinedAndSeparateWriteTests() {
        let payload = samplePayload(includeSummary: true)
        var opts = LectureExportOptions.defaultOptions(for: payload)
        opts.format = .pdf
        opts.combineIntoSingleDocument = false

        let tmpDir = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("lecture_export_test_\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tmpDir) }

        do {
            let artifacts = try LectureDocumentExporter.exportDocuments(payload: payload, options: opts)
            expectEqual(artifacts.count, 3, "separate export emits 3 artifacts for 3 sections")
            let written = try LectureDocumentExporter.write(artifacts: artifacts, to: tmpDir)
            expectEqual(written.count, 3, "wrote 3 separate files to disk")
            for url in written {
                expect(FileManager.default.fileExists(atPath: url.path), "file exists: \(url.lastPathComponent)")
            }
        } catch {
            expect(false, "separate files export threw: \(error)")
        }

        // No sections selected throws .noSectionsSelected
        var emptyOpts = LectureExportOptions()
        emptyOpts.includeNotes = false
        emptyOpts.includeSummary = false
        emptyOpts.includeTranscript = false
        do {
            _ = try LectureDocumentExporter.exportDocuments(payload: payload, options: emptyOpts)
            expect(false, "expected noSectionsSelected error")
        } catch LectureExportError.noSectionsSelected {
            expect(true, "empty selection throws LectureExportError.noSectionsSelected")
        } catch {
            expect(false, "unexpected error: \(error)")
        }
    }

    @MainActor
    private static func runSheetRenderingTests() {
        let payload = samplePayload()
        let controller = LectureExportSheetController(payload: payload) { _ in }
        let win = controller.buildSheetWindowForTesting()
        guard let cv = win.contentView else {
            expect(false, "export sheet missing contentView")
            return
        }
        expectEqual(controller.currentOptions.format, .pdf, "sheet defaults to PDF")
        expect(controller.currentOptions.combineIntoSingleDocument, "sheet defaults to combined document")

        for appearanceName in [NSAppearance.Name.aqua, .darkAqua] {
            cv.appearance = NSAppearance(named: appearanceName)
            cv.layoutSubtreeIfNeeded()
            if let rep = cv.bitmapImageRepForCachingDisplay(in: cv.bounds) {
                cv.cacheDisplay(in: cv.bounds, to: rep)
                expect(true, "export sheet rendered cleanly in \(appearanceName.rawValue)")
            } else {
                expect(false, "failed to render export sheet in \(appearanceName.rawValue)")
            }
        }
    }

    @MainActor
    private static func runAuditRegressionTests() {
        // M4-11: Footnote definition must not emit double colon '[^1]::'
        var fnPayload = samplePayload(includeSummary: false)
        fnPayload.notesMarkdown = "Claim[^1]\n\n[^1]: Proof details"
        let fnOpts = LectureExportOptions(
            format: .pdf,
            includeNotes: true,
            includeSummary: false,
            includeTranscript: false,
            combineIntoSingleDocument: true,
            includeHeaderMetadata: false,
            includeTimestamps: false
        )
        let fnAttr = LectureDocumentExporter.buildAttributedDocument(payload: fnPayload, sections: [.notes], options: fnOpts)
        expect(fnAttr.string.contains("[^1]: Proof details"), "M4-11: footnote renders with single colon")
        expect(!fnAttr.string.contains("[^1]::"), "M4-11: footnote does not emit double colon '[^1]::'")

        // M4-12: Whitespace-only timed transcript segments count as empty
        let wsTranscriptPayload = LectureExportPayload(
            title: "Empty Segments",
            spaceName: nil,
            date: Date(),
            durationSeconds: nil,
            notesMarkdown: "Notes here",
            summaryMarkdown: "",
            transcriptText: "",
            timedTranscriptSegments: [TranscriptTimedSegment(start: 0, end: 2, text: "   \n  ")]
        )
        expect(!wsTranscriptPayload.hasContent(for: .transcript), "M4-12: whitespace-only timed segments treated as empty")

        // M4-13: Angle-bracket link URL containing spaces survives export as clickable .link; empty mailto: dropped
        var linkPayload = samplePayload(includeSummary: false)
        linkPayload.notesMarkdown = "[Guide](<https://example.com/my guide.pdf>) and [BadMail](mailto:)"
        let linkAttr = LectureDocumentExporter.buildAttributedDocument(payload: linkPayload, sections: [.notes], options: fnOpts)
        var exportedLinks: [URL] = []
        linkAttr.enumerateAttribute(.link, in: NSRange(location: 0, length: linkAttr.length), options: []) { value, _, _ in
            if let url = value as? URL { exportedLinks.append(url) }
        }
        expect(exportedLinks.contains(where: { $0.absoluteString == "https://example.com/my%20guide.pdf" }), "M4-13: angle-bracket URL with space keeps clickable link")
        expect(!exportedLinks.contains(where: { $0.scheme?.lowercased() == "mailto" }), "M4-13: empty mailto: link is dropped")

        // M4-14: formatDuration clamps huge finite Double values safely without crashing
        let hugeFormatted = LectureDocumentExporter.formatDuration(1e20)
        expect(!hugeFormatted.isEmpty, "M4-14: formatDuration(1e20) returns non-empty string without trapping")
        let hugeNegFormatted = LectureDocumentExporter.formatDuration(-1e20)
        expectEqual(hugeNegFormatted, "00:00", "M4-14: formatDuration(-1e20) clamps safely to 00:00")
    }
}
