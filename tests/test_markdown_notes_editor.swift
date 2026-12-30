import AppKit
import Foundation

@main
struct MarkdownNotesEditorTests {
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

    private static func apply(_ text: String, _ edit: ObsidianMarkdownEngine.EditResult) -> String {
        (text as NSString).replacingCharacters(in: edit.replaceRange, with: edit.replacement)
    }

    @MainActor
    static func main() {
        let _ = NSApplication.shared

        runCoreBlockAndInlineTests()
        runFrontmatterTests()
        runCalloutTests()
        runFencedCodeBlockTests()
        runMathAndCommentTests()
        runTableTests()
        runChecklistAndOrderedListTests()
        runExtendedInlineTokenTests()
        runEditingMechanicsTests()
        runPopoverAndCalloutStyleTests()
        runAppKitIntegrationTests()
        runEditingToolbarTests()
        runClickAndFocusRegressionTests()
        runAuditRegressionTests()

        if failed > 0 {
            fputs("FAILED: \(failed) failed, \(passed) passed\n", stderr)
            exit(1)
        }
        print("OK: all \(passed) assertions passed")
    }

    // MARK: - 1 & 2. Core Block + Inline Parser Tests

    private static func runCoreBlockAndInlineTests() {
        let docText = [
            "# Heading 1",
            "### Heading 3",
            "###### Heading 6",
            "Plain paragraph with **bold**, *italic*, ***both***, ~~strike~~, `code`, [Obsidian](https://obsidian.md), and [04:12] [1:02:03].",
            "Keep snake_case_identifier and foo_bar_baz unstyled.",
            "- Unordered item",
            "1. First ordered",
            "- [ ] Open task",
            "- [x] Done task",
            "> Quoted line",
            "---",
            "```swift",
            "let x = **not_bold** // `not_code`",
            "```",
        ].joined(separator: "\n")

        let doc = ObsidianMarkdownEngine.parse(text: docText)
        expectEqual(doc.lines.count, 14, "parsed line count")

        if case let .heading(level, _, _) = doc.lines[0].blockKind {
            expectEqual(level, 1, "H1 level")
        } else { expect(false, "line 0 should be H1") }

        if case let .heading(level, _, _) = doc.lines[1].blockKind {
            expectEqual(level, 3, "H3 level")
        } else { expect(false, "line 1 should be H3") }

        if case let .heading(level, _, _) = doc.lines[2].blockKind {
            expectEqual(level, 6, "H6 level")
        } else { expect(false, "line 2 should be H6") }

        if case .unorderedList = doc.lines[5].blockKind {
            expect(true, "line 5 is unordered list")
        } else { expect(false, "line 5 should be unordered list") }

        if case let .orderedList(_, num, delimiter, _, _) = doc.lines[6].blockKind {
            expectEqual(num, 1, "line 6 ordered list number")
            expectEqual(delimiter, Character("."), "line 6 ordered list delimiter")
        } else { expect(false, "line 6 should be ordered list") }

        if case let .checklist(_, _, _, status, isChecked, _) = doc.lines[7].blockKind {
            expectEqual(status, Character(" "), "line 7 status char")
            expectEqual(isChecked, false, "line 7 unchecked checklist")
        } else { expect(false, "line 7 should be unchecked checklist") }

        if case let .checklist(_, _, _, status, isChecked, _) = doc.lines[8].blockKind {
            expectEqual(status, Character("x"), "line 8 status char")
            expectEqual(isChecked, true, "line 8 checked checklist")
        } else { expect(false, "line 8 should be checked checklist") }

        if case let .blockquote(_, _, depth) = doc.lines[9].blockKind {
            expectEqual(depth, 1, "line 9 blockquote depth")
        } else { expect(false, "line 9 should be blockquote") }

        if case .horizontalRule = doc.lines[10].blockKind {
            expect(true, "line 10 horizontal rule")
        } else { expect(false, "line 10 should be horizontal rule") }

        expectEqual(doc.fencedCodeBlocks.count, 1, "one fenced code block")

        let nsDoc = docText as NSString
        var sawBold = false, sawItalic = false, sawBoldItalic = false, sawStrike = false
        var sawCode = false, sawLink = false, sawStamp1 = false, sawStamp2 = false
        var falseItalicInSnakeCase = false
        var codeBlockTokens = false

        let codeBodyLine = doc.lines[12].lineRange
        for token in doc.inlineTokens {
            if NSIntersectionRange(token.fullRange, codeBodyLine).length > 0 {
                codeBlockTokens = true
            }
            switch token {
            case let .bold(_, _, content, _):
                if nsDoc.substring(with: content) == "bold" { sawBold = true }
            case let .italic(_, _, content, _):
                let s = nsDoc.substring(with: content)
                if s == "italic" { sawItalic = true }
                if s == "case" || s == "bar" { falseItalicInSnakeCase = true }
            case let .boldItalic(_, _, content, _):
                if nsDoc.substring(with: content) == "both" { sawBoldItalic = true }
            case let .strikethrough(_, _, content, _):
                if nsDoc.substring(with: content) == "strike" { sawStrike = true }
            case let .inlineCode(_, _, content, _):
                if nsDoc.substring(with: content) == "code" { sawCode = true }
            case let .link(_, _, label, _, url):
                if nsDoc.substring(with: label) == "Obsidian" && url == "https://obsidian.md" { sawLink = true }
            case let .timestamp(_, seconds):
                if seconds == 252 { sawStamp1 = true }
                if seconds == 3723 { sawStamp2 = true }
            default:
                break
            }
        }
        expect(sawBold, "detected **bold**")
        expect(sawItalic, "detected *italic*")
        expect(sawBoldItalic, "detected ***both***")
        expect(sawStrike, "detected ~~strike~~")
        expect(sawCode, "detected `code`")
        expect(sawLink, "detected [Obsidian](url)")
        expect(sawStamp1, "detected [04:12]")
        expect(sawStamp2, "detected [1:02:03]")
        expect(!falseItalicInSnakeCase, "snake_case did not trigger italic")
        expect(!codeBlockTokens, "inline tokens suppressed inside fenced code block")
    }

    // MARK: - 3. Frontmatter

    private static func runFrontmatterTests() {
        let fmText = [
            "---",
            "title: Demo",
            "tags: [cs101, demo]",
            "---",
            "Body",
            "---",
        ].joined(separator: "\n")

        let doc = ObsidianMarkdownEngine.parse(text: fmText)
        expect(doc.frontmatterBlock != nil, "frontmatter block detected on line 0")
        if case .frontmatterFence = doc.lines[0].blockKind {
            expect(true, "line 0 is frontmatter opening fence")
        } else { expect(false, "line 0 should be frontmatterFence") }
        if case .frontmatterBody = doc.lines[1].blockKind {
            expect(true, "line 1 is frontmatter body")
        } else { expect(false, "line 1 should be frontmatterBody") }
        if case .frontmatterFence = doc.lines[3].blockKind {
            expect(true, "line 3 is frontmatter closing fence")
        } else { expect(false, "line 3 should be frontmatterFence") }
        if case .horizontalRule = doc.lines[5].blockKind {
            expect(true, "non-line-0 --- is horizontal rule")
        } else { expect(false, "line 5 should be horizontalRule") }

        let notFrontmatter = "Intro\n---\ntitle: Nope\n---"
        let nonFMDoc = ObsidianMarkdownEngine.parse(text: notFrontmatter)
        expect(nonFMDoc.frontmatterBlock == nil, "non-line-0 --- does not start frontmatter")
        if case .horizontalRule = nonFMDoc.lines[1].blockKind {
            expect(true, "mid-document --- parsed as horizontalRule")
        } else { expect(false, "mid-document --- should be horizontalRule") }
    }

    // MARK: - 4. Callouts

    private static func runCalloutTests() {
        let aliasPairs: [(raw: String, canonical: String)] = [
            ("note", "note"),
            ("abstract", "abstract"),
            ("summary", "abstract"),
            ("tldr", "abstract"),
            ("info", "info"),
            ("todo", "todo"),
            ("tip", "tip"),
            ("hint", "tip"),
            ("important", "tip"),
            ("success", "success"),
            ("check", "success"),
            ("done", "success"),
            ("question", "question"),
            ("help", "question"),
            ("faq", "question"),
            ("warning", "warning"),
            ("caution", "warning"),
            ("attention", "warning"),
            ("failure", "failure"),
            ("fail", "failure"),
            ("missing", "failure"),
            ("danger", "danger"),
            ("error", "danger"),
            ("bug", "bug"),
            ("example", "example"),
            ("quote", "quote"),
            ("cite", "quote"),
            ("customtype", "customtype"),
        ]

        for pair in aliasPairs {
            let line = "> [!\(pair.raw)] Title"
            let doc = ObsidianMarkdownEngine.parse(text: line)
            if case let .calloutHeader(type, foldState, _, _, foldRange, titleRange, depth) = doc.lines[0].blockKind {
                expectEqual(type, pair.canonical, "callout alias '\(pair.raw)' -> '\(pair.canonical)'")
                expectEqual(foldState, .none, "default foldState is .none")
                expect(foldRange == nil, "unfolded callout has nil foldMarkerRange")
                expectEqual((line as NSString).substring(with: titleRange), "Title", "callout custom title for \(pair.raw)")
                expectEqual(depth, 1, "callout depth")
            } else {
                expect(false, "expected calloutHeader for '\(pair.raw)'")
            }
        }

        let foldable = [
            "> [!warning]+ Heads Up",
            "> Body line 1",
            "> Body line 2",
            "",
            "> [!faq]- Collapsed Q",
            "> Hidden answer",
        ].joined(separator: "\n")
        let fDoc = ObsidianMarkdownEngine.parse(text: foldable)
        expectEqual(fDoc.calloutBlocks.count, 2, "two callout blocks")

        if case let .calloutHeader(type, foldState, _, _, foldRange, titleRange, _) = fDoc.lines[0].blockKind {
            expectEqual(type, "warning", "expanded callout type")
            expectEqual(foldState, .expanded, "expanded callout foldState")
            expect(foldRange != nil, "expanded callout has foldMarkerRange")
            expectEqual((foldable as NSString).substring(with: titleRange), "Heads Up", "expanded custom title")
        } else { expect(false, "line 0 should be expanded calloutHeader") }

        if case let .calloutBody(type, _, contentRange, depth) = fDoc.lines[1].blockKind {
            expectEqual(type, "warning", "body inherits warning type")
            expectEqual(depth, 1, "body depth")
            expectEqual((foldable as NSString).substring(with: contentRange), "Body line 1", "callout body content")
        } else { expect(false, "line 1 should be calloutBody") }

        if case let .calloutHeader(type, foldState, _, _, foldRange, _, _) = fDoc.lines[4].blockKind {
            expectEqual(type, "question", "faq alias -> question")
            expectEqual(foldState, .collapsed, "collapsed callout foldState")
            expect(foldRange != nil, "collapsed callout has foldMarkerRange")
        } else { expect(false, "line 4 should be collapsed calloutHeader") }

        // toggleCalloutFold: + -> -, - -> +, unfolded -> -
        let headerExp = "> [!note]+ T"
        if let e1 = ObsidianMarkdownEngine.toggleCalloutFold(at: NSRange(location: 0, length: headerExp.utf16.count), in: headerExp) {
            let after1 = apply(headerExp, e1)
            expectEqual(after1, "> [!note]- T", "toggleCalloutFold expanded -> collapsed")
            if let e2 = ObsidianMarkdownEngine.toggleCalloutFold(at: NSRange(location: 0, length: after1.utf16.count), in: after1) {
                expectEqual(apply(after1, e2), "> [!note]+ T", "toggleCalloutFold collapsed -> expanded")
            } else { expect(false, "expected second toggleCalloutFold") }
        } else { expect(false, "expected toggleCalloutFold on expanded callout") }

        let headerPlain = "> [!note] T"
        if let e3 = ObsidianMarkdownEngine.toggleCalloutFold(at: NSRange(location: 0, length: headerPlain.utf16.count), in: headerPlain) {
            expectEqual(apply(headerPlain, e3), "> [!note]- T", "toggleCalloutFold unfolded -> collapsed")
        } else { expect(false, "expected toggleCalloutFold on unfolded callout") }

        // changeCalloutType
        if let changed = ObsidianMarkdownEngine.changeCalloutType(in: headerExp, headerLineRange: NSRange(location: 0, length: headerExp.utf16.count), newType: "danger") {
            expectEqual(apply(headerExp, changed), "> [!danger]+ T", "changeCalloutType preserves fold and title")
        } else { expect(false, "expected changeCalloutType edit") }

        // handleReturn inside callout header and body
        let ch = "> [!tip] Useful"
        if let r = ObsidianMarkdownEngine.handleReturn(in: ch, selectedRange: NSRange(location: ch.utf16.count, length: 0)) {
            expectEqual(apply(ch, r), "> [!tip] Useful\n> ", "Return in callout header inserts '> '")
        } else { expect(false, "expected Return continuation from callout header") }

        let cb = "> [!tip] Useful\n> Point A"
        if let r = ObsidianMarkdownEngine.handleReturn(in: cb, selectedRange: NSRange(location: cb.utf16.count, length: 0)) {
            expectEqual(apply(cb, r), "> [!tip] Useful\n> Point A\n> ", "Return in callout body continues '> '")
        } else { expect(false, "expected Return continuation from callout body") }

        let cbEmpty = "> [!tip] Useful\n> "
        if let r = ObsidianMarkdownEngine.handleReturn(in: cbEmpty, selectedRange: NSRange(location: cbEmpty.utf16.count, length: 0)) {
            expectEqual(apply(cbEmpty, r), "> [!tip] Useful\n", "Return on empty callout body exits")
        } else { expect(false, "expected Return exit on empty callout body") }
    }

    // MARK: - 5. Fenced Code Blocks

    private static func runFencedCodeBlockTests() {
        let nested = [
            "````markdown",
            "```swift",
            "let a = 1",
            "```",
            "````",
            "~~~python",
            "print('hi')",
            "~~~",
        ].joined(separator: "\n")

        let doc = ObsidianMarkdownEngine.parse(text: nested)
        expectEqual(doc.fencedCodeBlocks.count, 2, "nested 4-backtick block + tilde block = 2 blocks")
        expectEqual(doc.fencedCodeBlocks[0].language, "markdown", "first fence language extracted")
        expectEqual(doc.fencedCodeBlocks[1].language, "python", "tilde fence language extracted")
        if case .codeBlockBody = doc.lines[1].blockKind {
            expect(true, "inner shorter ``` stays codeBlockBody inside ```` fence")
        } else { expect(false, "inner ``` should remain codeBlockBody") }
        if case let .codeFence(_, langRange) = doc.lines[5].blockKind {
            expect(langRange != nil, "tilde opening fence exposes languageRange")
            expectEqual((nested as NSString).substring(with: langRange!), "python", "tilde languageRange content")
        } else { expect(false, "line 5 should be codeFence") }
    }

    // MARK: - 6. Math & Comment Blocks + Inline Math

    private static func runMathAndCommentTests() {
        let text = [
            "$$E = mc^2$$",
            "$$",
            "\\int_0^1 x^2 dx = \\frac{1}{3}",
            "$$",
            "Inline math $x_i + y_j$ should not italicize.",
            "%%",
            "hidden block **not bold**",
            "%%",
            "Visible %%hidden inline%% text.",
        ].joined(separator: "\n")

        let doc = ObsidianMarkdownEngine.parse(text: text)
        let ns = text as NSString
        expectEqual(doc.mathBlocks.count, 2, "single-line and multi-line math blocks detected")
        expectEqual(doc.commentBlocks.count, 1, "one block comment detected")

        if case .mathFence = doc.lines[1].blockKind {
            expect(true, "line 1 is mathFence")
        } else { expect(false, "line 1 should be mathFence") }
        if case .mathBlockBody = doc.lines[2].blockKind {
            expect(true, "line 2 is mathBlockBody")
        } else { expect(false, "line 2 should be mathBlockBody") }
        if case .commentBlockFence = doc.lines[5].blockKind {
            expect(true, "line 5 is commentBlockFence")
        } else { expect(false, "line 5 should be commentBlockFence") }
        if case .commentBlockBody = doc.lines[6].blockKind {
            expect(true, "line 6 is commentBlockBody")
        } else { expect(false, "line 6 should be commentBlockBody") }

        var sawInlineMath = false
        var sawFalseItalicInMath = false
        var sawInlineComment = false
        var sawBoldInCommentBlock = false
        let commentBodyLine = doc.lines[6].lineRange
        for token in doc.inlineTokens {
            if NSIntersectionRange(token.fullRange, commentBodyLine).length > 0 {
                sawBoldInCommentBlock = true
            }
            switch token {
            case let .inlineMath(_, _, content, _):
                if ns.substring(with: content) == "x_i + y_j" { sawInlineMath = true }
            case let .italic(_, _, content, _):
                let s = ns.substring(with: content)
                if s.contains("i") && s.contains("y") { sawFalseItalicInMath = true }
            case let .inlineComment(_, _, content, _):
                if ns.substring(with: content) == "hidden inline" { sawInlineComment = true }
            default:
                break
            }
        }
        expect(sawInlineMath, "detected inline math $x_i + y_j$")
        expect(!sawFalseItalicInMath, "inline math did not trigger italic on underscores")
        expect(sawInlineComment, "detected inline comment %%hidden inline%%")
        expect(!sawBoldInCommentBlock, "tokens suppressed inside comment block")

        let commentWithPercent = "%%\nLine with 50%% growth\nmore\n%%"
        let percentDoc = ObsidianMarkdownEngine.parse(text: commentWithPercent)
        expectEqual(percentDoc.commentBlocks.count, 1, "percent signs inside a comment body do not close the block")
        if case .commentBlockBody = percentDoc.lines[1].blockKind {
            expect(true, "50%% growth stays comment body")
        } else {
            expect(false, "50%% growth should stay comment body, got \(percentDoc.lines[1].blockKind)")
        }
        if case .commentBlockBody = percentDoc.lines[2].blockKind {
            expect(true, "line after 50%% stays comment body")
        } else {
            expect(false, "line after 50%% should stay comment body")
        }

        let mathWithTrailingFence = "$$\nx = 1 + 2$$\n$$"
        let trailingMathDoc = ObsidianMarkdownEngine.parse(text: mathWithTrailingFence)
        expectEqual(trailingMathDoc.mathBlocks.count, 1, "math body ending in $$ does not close the block")
        if case .mathBlockBody = trailingMathDoc.lines[1].blockKind {
            expect(true, "x = 1 + 2$$ stays math body")
        } else {
            expect(false, "x = 1 + 2$$ should stay math body, got \(trailingMathDoc.lines[1].blockKind)")
        }
    }

    // MARK: - 7. Pipe Tables

    private static func runTableTests() {
        let table = [
            "| Left | Center | Right |",
            "| :--- | :----: | ----: |",
            "| a\\|b | **c** | 12 |",
            "| d | e | f |",
        ].joined(separator: "\n")

        let doc = ObsidianMarkdownEngine.parse(text: table)
        expectEqual(doc.tableBlocks.count, 1, "one table block")
        if let tb = doc.tableBlocks.first {
            expectEqual(tb.columnCount, 3, "table column count")
            expectEqual(tb.alignments, [.left, .center, .right], "table column alignments")
            expectEqual(tb.rowLineRanges.count, 4, "header + separator + 2 data rows")
        }
        if case let .tableHeader(cells) = doc.lines[0].blockKind {
            expectEqual(cells.count, 3, "header cell count")
            expectEqual((table as NSString).substring(with: cells[0]).trimmingCharacters(in: .whitespaces), "Left", "first header cell")
        } else { expect(false, "line 0 should be tableHeader") }

        if case let .tableRow(cells, rowIndex) = doc.lines[2].blockKind {
            expectEqual(rowIndex, 0, "first body row index")
            expectEqual(cells.count, 3, "escaped pipe keeps 3 cells")
            expect((table as NSString).substring(with: cells[0]).contains("a\\|b"), "escaped pipe preserved inside cell")
        } else { expect(false, "line 2 should be tableRow") }

        // Tab forward across cells
        let firstCellStart = (table as NSString).range(of: "Left").location
        if let t1 = ObsidianMarkdownEngine.handleTab(in: table, selectedRange: NSRange(location: firstCellStart, length: 0), isShift: false) {
            expectEqual((table as NSString).substring(with: t1.newSelection).trimmingCharacters(in: .whitespaces), "Center", "Tab moves to Center cell")
            // Shift-Tab back
            if let back = ObsidianMarkdownEngine.handleTab(in: table, selectedRange: t1.newSelection, isShift: true) {
                expectEqual((table as NSString).substring(with: back.newSelection).trimmingCharacters(in: .whitespaces), "Left", "Shift-Tab moves back to Left cell")
            } else { expect(false, "expected Shift-Tab inside table") }
        } else { expect(false, "expected Tab inside table") }

        let separatorLoc = (table as NSString).range(of: ":----:").location
        if let separatorTab = ObsidianMarkdownEngine.handleTab(in: table, selectedRange: NSRange(location: separatorLoc, length: 0), isShift: false) {
            expect(separatorTab.newSelection.location >= 0, "Tab on the table separator stays inside the document")
        } else {
            expect(false, "expected Tab on the table separator to navigate")
        }

        // Tab on last cell auto-appends a row
        let lastCellLoc = (table as NSString).range(of: "f", options: .backwards).location
        if let appendEdit = ObsidianMarkdownEngine.handleTab(in: table, selectedRange: NSRange(location: lastCellLoc, length: 0), isShift: false) {
            let expanded = apply(table, appendEdit)
            let expandedDoc = ObsidianMarkdownEngine.parse(text: expanded)
            expectEqual(expandedDoc.tableBlocks.first?.rowLineRanges.count, 5, "Tab on last cell appends new table row")
            expect(appendEdit.newSelection.location > (table as NSString).length, "Tab on last cell moves caret into appended row")
        } else { expect(false, "expected Tab on last cell to append row") }
    }

    // MARK: - 8. Checklists & Ordered Lists

    private static func runChecklistAndOrderedListTests() {
        let statuses: [(char: String, checked: Bool)] = [
            (" ", false),
            ("x", true),
            ("X", true),
            ("-", true),
            ("?", false),
            (">", false),
            ("!", false),
        ]
        for s in statuses {
            let line = "- [\(s.char)] item"
            let doc = ObsidianMarkdownEngine.parse(text: line)
            if case let .checklist(_, _, _, statusChar, isChecked, _) = doc.lines[0].blockKind {
                expectEqual(String(statusChar), s.char, "checklist status '[\(s.char)]'")
                expectEqual(isChecked, s.checked, "checklist isChecked for '[\(s.char)]'")
            } else {
                expect(false, "expected checklist for '\(line)'")
            }
        }

        // Toggle custom status via toggleCheckbox
        let dashTask = "- [-] cancelled"
        if let edit = ObsidianMarkdownEngine.toggleCheckbox(at: (dashTask as NSString).range(of: "[-]"), in: dashTask) {
            expectEqual(apply(dashTask, edit), "- [ ] cancelled", "toggleCheckbox [-] -> [ ]")
        } else { expect(false, "expected toggleCheckbox on [-]") }

        // Ordered list with `1)` delimiter
        let parenList = "1) First"
        let pDoc = ObsidianMarkdownEngine.parse(text: parenList)
        if case let .orderedList(_, number, delimiter, _, _) = pDoc.lines[0].blockKind {
            expectEqual(number, 1, "ordered list number 1)")
            expectEqual(delimiter, Character(")"), "ordered list delimiter ')'")
        } else { expect(false, "expected orderedList for '1) First'") }
        if let r = ObsidianMarkdownEngine.handleReturn(in: parenList, selectedRange: NSRange(location: parenList.utf16.count, length: 0)) {
            expectEqual(apply(parenList, r), "1) First\n2) ", "Return preserves ')' delimiter")
        } else { expect(false, "expected Return continuation for 1)") }
    }

    // MARK: - 9. Extended Inline Tokens

    private static func runExtendedInlineTokenTests() {
        let text = [
            "Escaped \\*not italic\\* and \\#notTag.",
            "Highlights: ==plain== ==🔴Red== ==🟠Orange== ==🟡Yellow== ==🟢Green== ==🔵Blue== ==🟣Purple==",
            "Links: [[Target]] [[Target|Alias]] ![[Embed]]",
            "Footnotes: claim[^1] and tags #tag #nested/tag #y1984 not #1984.",
            "[^1]: Footnote body",
        ].joined(separator: "\n")

        let doc = ObsidianMarkdownEngine.parse(text: text)
        let ns = text as NSString

        var escapedChars: [String] = []
        var highlightColors: [ObsidianMarkdownEngine.HighlightColor] = []
        var wikilinks: [(target: String, display: String, isEmbed: Bool)] = []
        var footnoteRefs: [String] = []
        var tags: [String] = []
        var sawEscapedItalic = false

        for token in doc.inlineTokens {
            switch token {
            case let .escapedChar(_, _, charRange):
                escapedChars.append(ns.substring(with: charRange))
            case let .highlight(_, _, _, _, color):
                highlightColors.append(color)
            case let .wikilink(_, _, displayRange, _, target, isEmbed):
                wikilinks.append((target, ns.substring(with: displayRange), isEmbed))
            case let .footnoteRef(_, _, labelRange, _):
                footnoteRefs.append(ns.substring(with: labelRange))
            case let .tag(_, name):
                tags.append(name)
            case let .italic(_, _, content, _):
                if ns.substring(with: content).contains("not italic") { sawEscapedItalic = true }
            default:
                break
            }
        }

        expect(escapedChars.contains("*"), "escaped \\* parsed")
        expect(escapedChars.contains("#"), "escaped \\# parsed")
        expect(!sawEscapedItalic, "escaped \\* suppresses italic")
        expectEqual(
            highlightColors,
            [.defaultYellow, .red, .orange, .yellow, .green, .blue, .purple],
            "all 7 highlight colors parsed"
        )
        expectEqual(wikilinks.count, 3, "3 wikilinks/embeds parsed")
        expect(wikilinks.contains(where: { $0.target == "Target" && $0.display == "Target" && !$0.isEmbed }), "plain [[Target]]")
        expect(wikilinks.contains(where: { $0.target == "Target" && $0.display == "Alias" && !$0.isEmbed }), "aliased [[Target|Alias]]")
        expect(wikilinks.contains(where: { $0.target == "Embed" && $0.display == "Embed" && $0.isEmbed }), "embed ![[Embed]]")
        expectEqual(footnoteRefs, ["1"], "footnote ref [^1] parsed")
        expect(tags.contains("tag"), "tag #tag parsed")
        expect(tags.contains("nested/tag"), "nested tag #nested/tag parsed")
        expect(tags.contains("y1984"), "alphanumeric tag #y1984 parsed")
        expect(!tags.contains("1984"), "numeric-only #1984 rejected")
        expect(!tags.contains("notTag"), "escaped \\#notTag rejected")

        if case let .footnoteDefinition(labelRange, contentRange) = doc.lines[4].blockKind {
            expectEqual(ns.substring(with: labelRange), "[^1]:", "footnote definition labelRange")
            expectEqual(ns.substring(with: contentRange).trimmingCharacters(in: .whitespaces), "Footnote body", "footnote definition content")
        } else {
            expect(false, "line 4 should be footnoteDefinition")
        }
    }

    // MARK: - 10. Editing Mechanics

    private static func runEditingMechanicsTests() {
        // Return continuation & exits
        let ul = "- hello"
        if let e = ObsidianMarkdownEngine.handleReturn(in: ul, selectedRange: NSRange(location: ul.utf16.count, length: 0)) {
            expectEqual(apply(ul, e), "- hello\n- ", "unordered list Enter continuation")
        } else { expect(false, "expected unordered list continuation") }

        let ulEmpty = "- "
        if let e = ObsidianMarkdownEngine.handleReturn(in: ulEmpty, selectedRange: NSRange(location: ulEmpty.utf16.count, length: 0)) {
            expectEqual(apply(ulEmpty, e), "", "empty unordered list Enter exits list")
        } else { expect(false, "expected unordered list exit") }

        let ol = "3. third"
        if let e = ObsidianMarkdownEngine.handleReturn(in: ol, selectedRange: NSRange(location: ol.utf16.count, length: 0)) {
            expectEqual(apply(ol, e), "3. third\n4. ", "ordered list Enter increments")
        } else { expect(false, "expected ordered list continuation") }

        let chk = "- [x] done"
        if let e = ObsidianMarkdownEngine.handleReturn(in: chk, selectedRange: NSRange(location: chk.utf16.count, length: 0)) {
            expectEqual(apply(chk, e), "- [x] done\n- [ ] ", "checked checklist continues unchecked")
        } else { expect(false, "expected checklist continuation") }

        let bq = "> note"
        if let e = ObsidianMarkdownEngine.handleReturn(in: bq, selectedRange: NSRange(location: bq.utf16.count, length: 0)) {
            expectEqual(apply(bq, e), "> note\n> ", "blockquote Enter continuation")
        } else { expect(false, "expected blockquote continuation") }

        let bqEmpty = "> "
        if let e = ObsidianMarkdownEngine.handleReturn(in: bqEmpty, selectedRange: NSRange(location: bqEmpty.utf16.count, length: 0)) {
            expectEqual(apply(bqEmpty, e), "", "empty blockquote Enter exits")
        } else { expect(false, "expected blockquote exit") }

        // Shift+Return soft indented newline inside list
        if let sr = ObsidianMarkdownEngine.handleShiftReturn(in: ul, selectedRange: NSRange(location: ul.utf16.count, length: 0)) {
            expectEqual(apply(ul, sr), "- hello\n  ", "Shift-Return inserts indented continuation inside list")
        } else { expect(false, "expected handleShiftReturn inside unordered list") }

        // Tab / Shift-Tab multi-line indent & outdent
        let multi = "- a\n- b"
        if let e = ObsidianMarkdownEngine.handleTab(in: multi, selectedRange: NSRange(location: 0, length: multi.utf16.count), isShift: false) {
            expectEqual(apply(multi, e), "  - a\n  - b", "multi-line Tab indents")
            if let out = ObsidianMarkdownEngine.handleTab(in: apply(multi, e), selectedRange: e.newSelection, isShift: true) {
                expectEqual(apply(apply(multi, e), out), "- a\n- b", "multi-line Shift-Tab outdents")
            } else { expect(false, "expected multi-line outdent") }
        } else { expect(false, "expected multi-line indent") }

        // Inline wrap/unwrap, link, checkbox lines, delimiter wrap
        let plain = "hello world"
        let boldWrap = ObsidianMarkdownEngine.toggleInlineWrap(in: plain, selectedRange: NSRange(location: 6, length: 5), open: "**", close: "**")
        expectEqual(apply(plain, boldWrap), "hello **world**", "wrap bold")
        expectEqual(boldWrap.newSelection, NSRange(location: 8, length: 5), "bold keeps inner selected")
        let boldUnwrap = ObsidianMarkdownEngine.toggleInlineWrap(in: apply(plain, boldWrap), selectedRange: boldWrap.newSelection, open: "**", close: "**")
        expectEqual(apply(apply(plain, boldWrap), boldUnwrap), "hello world", "unwrap bold")

        let emptyLink = ObsidianMarkdownEngine.insertLink(in: "", selectedRange: NSRange(location: 0, length: 0))
        expectEqual(emptyLink.replacement, "[](url)", "empty link template")
        expectEqual(emptyLink.newSelection, NSRange(location: 1, length: 0), "empty link caret inside []")

        let textLink = ObsidianMarkdownEngine.insertLink(in: "docs", selectedRange: NSRange(location: 0, length: 4))
        expectEqual(apply("docs", textLink), "[docs](url)", "text link wrap")
        expectEqual(textLink.newSelection, NSRange(location: 7, length: 3), "text link selects url")

        let urlText = "https://example.com"
        let urlLink = ObsidianMarkdownEngine.insertLink(in: urlText, selectedRange: NSRange(location: 0, length: urlText.utf16.count))
        expectEqual(apply(urlText, urlLink), "[](https://example.com)", "URL link wrap")
        expectEqual(urlLink.newSelection, NSRange(location: 1, length: 0), "URL link caret inside []")

        let cycled1 = ObsidianMarkdownEngine.toggleCheckboxLines(in: "task", selectedRange: NSRange(location: 0, length: 0))
        expectEqual(apply("task", cycled1), "- [ ] task", "plain -> unchecked")
        let cycled2 = ObsidianMarkdownEngine.toggleCheckboxLines(in: "- [ ] task", selectedRange: NSRange(location: 0, length: 0))
        expectEqual(apply("- [ ] task", cycled2), "- [x] task", "unchecked -> checked")
        let cycled3 = ObsidianMarkdownEngine.toggleCheckboxLines(in: "- [x] task", selectedRange: NSRange(location: 0, length: 0))
        expectEqual(apply("- [x] task", cycled3), "- [ ] task", "checked -> unchecked")

        if let delimWrap = ObsidianMarkdownEngine.wrapSelectionOnDelimiter(in: "note", selectedRange: NSRange(location: 0, length: 4), typed: "[") {
            expectEqual(apply("note", delimWrap), "[note]", "wrap on [ delimiter")
        } else { expect(false, "expected delimiter wrap") }

        // autoPairOnTypedChar: pairs, triple-backtick expansion, smart overtype
        if let pair = ObsidianMarkdownEngine.autoPairOnTypedChar(in: "", selectedRange: NSRange(location: 0, length: 0), typed: "(") {
            expectEqual(pair.replacement, "()", "auto-pair '(' -> '()'")
            expectEqual(pair.newSelection, NSRange(location: 1, length: 0), "auto-pair caret inside '()'")
        } else { expect(false, "expected '(' auto-pair") }

        if let over = ObsidianMarkdownEngine.autoPairOnTypedChar(in: "()", selectedRange: NSRange(location: 1, length: 0), typed: ")") {
            expectEqual(over.replacement, "", "smart overtype consumes closing ')'")
            expectEqual(over.newSelection, NSRange(location: 2, length: 0), "smart overtype advances caret")
        } else { expect(false, "expected smart overtype on ')'") }

        let twoTicks = "``"
        if let fence = ObsidianMarkdownEngine.autoPairOnTypedChar(in: twoTicks, selectedRange: NSRange(location: 2, length: 0), typed: "`") {
            expectEqual(apply(twoTicks, fence), "```\n\n```", "triple backtick expands to fenced code block")
            expectEqual(fence.newSelection, NSRange(location: 4, length: 0), "triple backtick caret on middle line")
        } else { expect(false, "expected triple-backtick expansion") }

        // smartBackspace
        if let sb = ObsidianMarkdownEngine.smartBackspace(in: "()", selectedRange: NSRange(location: 1, length: 0)) {
            expectEqual(apply("()", sb), "", "smartBackspace deletes empty ()")
        } else { expect(false, "expected smartBackspace for ()") }
        if let sb2 = ObsidianMarkdownEngine.smartBackspace(in: "****", selectedRange: NSRange(location: 2, length: 0)) {
            expectEqual(apply("****", sb2), "", "smartBackspace deletes empty ****")
        } else { expect(false, "expected smartBackspace for ****") }

        // smartPasteURL
        if let sp = ObsidianMarkdownEngine.smartPasteURL(in: "Docs", selectedRange: NSRange(location: 0, length: 4), pastedText: "https://example.com") {
            expectEqual(apply("Docs", sp), "[Docs](https://example.com)", "smartPasteURL wraps selection")
        } else { expect(false, "expected smartPasteURL edit") }
        expect(ObsidianMarkdownEngine.smartPasteURL(in: "Docs", selectedRange: NSRange(location: 0, length: 4), pastedText: "not a url") == nil, "smartPasteURL ignores non-URL text")

        // deleteCurrentLines (⌘⇧K)
        let threeLines = "one\ntwo\nthree"
        let delEdit = ObsidianMarkdownEngine.deleteCurrentLines(in: threeLines, selectedRange: NSRange(location: 5, length: 0))
        expectEqual(apply(threeLines, delEdit), "one\nthree", "deleteCurrentLines removes middle line")

        // moveLines (⌥↑ / ⌥↓)
        if let moveUp = ObsidianMarkdownEngine.moveLines(in: threeLines, selectedRange: NSRange(location: 5, length: 0), up: true) {
            expectEqual(apply(threeLines, moveUp), "two\none\nthree", "moveLines up swaps with previous line")
        } else { expect(false, "expected moveLines up") }
        if let moveDown = ObsidianMarkdownEngine.moveLines(in: threeLines, selectedRange: NSRange(location: 5, length: 0), up: false) {
            expectEqual(apply(threeLines, moveDown), "one\nthree\ntwo", "moveLines down swaps with next line")
        } else { expect(false, "expected moveLines down") }

        // lineRangeForEmptySelectionCopyOrCut
        if let lineRange = ObsidianMarkdownEngine.lineRangeForEmptySelectionCopyOrCut(in: threeLines, selectedRange: NSRange(location: 5, length: 0)) {
            expectEqual((threeLines as NSString).substring(with: lineRange), "two\n", "empty selection copy/cut targets current line")
        } else { expect(false, "expected lineRangeForEmptySelectionCopyOrCut") }
        expect(ObsidianMarkdownEngine.lineRangeForEmptySelectionCopyOrCut(in: threeLines, selectedRange: NSRange(location: 0, length: 3)) == nil, "non-empty selection returns nil")

        // insertBlockSnippet (wraps selection for callout/code/math)
        let wrappedCallout = ObsidianMarkdownEngine.insertBlockSnippet(in: "alpha\nbeta", selectedRange: NSRange(location: 0, length: 10), snippet: .callout)
        let calloutOut = apply("alpha\nbeta", wrappedCallout)
        expect(calloutOut.hasPrefix("> [!note]"), "insertBlockSnippet .callout starts with callout header")
        expect(calloutOut.contains("> alpha") && calloutOut.contains("> beta"), "insertBlockSnippet .callout wraps selected lines")

        let wrappedCode = ObsidianMarkdownEngine.insertBlockSnippet(in: "let x = 1", selectedRange: NSRange(location: 0, length: 9), snippet: .code)
        let codeOut = apply("let x = 1", wrappedCode)
        expect(codeOut.contains("```") && codeOut.contains("let x = 1"), "insertBlockSnippet .code wraps selection")

        // Trigger queries
        if let sq = ObsidianMarkdownEngine.slashCommandQuery(in: "Hello /cal", selectedRange: NSRange(location: 10, length: 0)) {
            expectEqual(sq.query, "cal", "slashCommandQuery extracts 'cal'")
            expectEqual(sq.triggerRange, NSRange(location: 6, length: 4), "slashCommandQuery range covers '/cal'")
        } else { expect(false, "expected slashCommandQuery match") }
        expect(ObsidianMarkdownEngine.slashCommandQuery(in: "a/b", selectedRange: NSRange(location: 3, length: 0)) == nil, "slashCommandQuery rejects mid-word '/'")

        if let wq = ObsidianMarkdownEngine.wikilinkQuery(in: "See [[Lect", selectedRange: NSRange(location: 10, length: 0)) {
            expectEqual(wq.query, "Lect", "wikilinkQuery extracts 'Lect'")
            expectEqual(wq.triggerRange, NSRange(location: 4, length: 6), "wikilinkQuery range covers '[[Lect'")
        } else { expect(false, "expected wikilinkQuery match") }
        expect(ObsidianMarkdownEngine.wikilinkQuery(in: "See [[Done]] next", selectedRange: NSRange(location: 17, length: 0)) == nil, "wikilinkQuery rejects closed wikilink")
    }

    // MARK: - 11. Popovers & Callout Styles

    @MainActor
    private static func runPopoverAndCalloutStyleTests() {
        // Callout style coverage
        expectEqual(ObsidianCalloutStyle.allCanonicalTypes.count, 13, "13 canonical callout styles")
        expectEqual(ObsidianCalloutStyle.style(for: "summary").canonicalType, "abstract", "style alias summary->abstract")
        expectEqual(ObsidianCalloutStyle.style(for: "hint").canonicalType, "tip", "style alias hint->tip")
        expectEqual(ObsidianCalloutStyle.style(for: "faq").canonicalType, "question", "style alias faq->question")
        expectEqual(ObsidianCalloutStyle.style(for: "caution").canonicalType, "warning", "style alias caution->warning")
        expectEqual(ObsidianCalloutStyle.style(for: "fail").canonicalType, "failure", "style alias fail->failure")
        expectEqual(ObsidianCalloutStyle.style(for: "error").canonicalType, "danger", "style alias error->danger")
        expectEqual(ObsidianCalloutStyle.style(for: "cite").canonicalType, "quote", "style alias cite->quote")
        expectEqual(ObsidianCalloutStyle.style(for: "unknown-xyz").canonicalType, "note", "unknown callout falls back to note")

        // Slash command item filtering
        let allItems = MarkdownSlashCommandItem.filtered(query: "")
        expect(allItems.count >= 12, "slash commands list populated")
        expect(MarkdownSlashCommandItem.filtered(query: "callout").contains(where: { $0.id == "callout" }), "filter finds callout")
        expect(MarkdownSlashCommandItem.filtered(query: "zzzz-no-match").isEmpty, "filter returns empty for unmatched query")

        // Slash popover wraparound & empty state
        let anchor = NSRect(x: -3500, y: -3500, width: 2, height: 18)
        let slashPopover = MarkdownSlashCommandPopover()
        slashPopover.show(relativeTo: anchor, query: "", onSelect: { _ in })
        expect(slashPopover.isVisible, "slash popover visible after show")
        let count = slashPopover.currentItems.count
        expect(count > 1, "slash popover has multiple items")
        slashPopover.moveSelection(delta: -1)
        expectEqual(slashPopover.selectedIndex, count - 1, "slash popover wraps backward to last item")
        slashPopover.moveSelection(delta: 1)
        expectEqual(slashPopover.selectedIndex, 0, "slash popover wraps forward to first item")
        slashPopover.updateQuery("no-such-cmd-xyz")
        expect(slashPopover.currentItems.isEmpty, "slash popover handles empty filter state")
        slashPopover.moveSelection(delta: 1)
        slashPopover.dismiss()
        expect(!slashPopover.isVisible, "slash popover hidden after dismiss")

        // Wikilink popover filtering, wraparound & empty state
        let wikiPopover = MarkdownWikilinkPopover()
        wikiPopover.show(
            relativeTo: anchor,
            candidates: ["Linear Algebra", "Calculus II", "Linear Systems", "Algorithms"],
            query: "lin",
            onSelect: { _ in }
        )
        expect(wikiPopover.isVisible, "wikilink popover visible after show")
        expectEqual(wikiPopover.currentSuggestions, ["Linear Algebra", "Linear Systems"], "wikilink prefix filtering")
        wikiPopover.moveSelection(delta: 1)
        expectEqual(wikiPopover.selectedIndex, 1, "wikilink selection advances")
        wikiPopover.moveSelection(delta: 1)
        expectEqual(wikiPopover.selectedIndex, 0, "wikilink selection wraps forward")
        wikiPopover.updateQuery("missing-note-xyz")
        expect(wikiPopover.currentSuggestions.isEmpty, "wikilink popover handles empty state")
        wikiPopover.dismiss()
        expect(!wikiPopover.isVisible, "wikilink popover hidden after dismiss")
    }

    // MARK: - 12. Live AppKit Integration Tests

    @MainActor
    private static func runAppKitIntegrationTests() {
        let window = NSWindow(
            contentRect: NSRect(x: -4000, y: -4000, width: 720, height: 640),
            styleMask: [.titled],
            backing: .buffered,
            defer: false
        )
        let editor = ObsidianMarkdownNotesTextView(frame: NSRect(x: 0, y: 0, width: 720, height: 640))
        editor.textContainer?.widthTracksTextView = true
        editor.isVerticallyResizable = true
        window.contentView = editor
        window.layoutIfNeeded()

        // Mode toggle callback + Source vs Live Preview visibility
        var reportedModes: [ObsidianMarkdownNotesTextView.EditingMode] = []
        editor.onEditingModeChanged = { mode in
            reportedModes.append(mode)
        }
        expectEqual(editor.currentEditingMode, .livePreview, "editor starts in .livePreview")

        let sample = "# Title Line\nBody with **bold** word\n- [ ] Check me"
        editor.string = sample
        editor.setSelectedRange(NSRange(location: (sample as NSString).length, length: 0))
        window.layoutIfNeeded()

        expectEqual(editor.string, sample, "raw Markdown preserved after Live Preview styling")

        let boldOpenOffset = (sample as NSString).range(of: "**bold**").location
        if let storage = editor.textStorage {
            let hMarkerFont = storage.attribute(.font, at: 0, effectiveRange: nil) as? NSFont
            let hMarkerColor = storage.attribute(.foregroundColor, at: 0, effectiveRange: nil) as? NSColor
            expect((hMarkerFont?.pointSize ?? 14) < 1.0, "Live Preview collapses inactive heading marker")
            expect(hMarkerColor == .clear, "Live Preview makes inactive heading marker transparent")

            let bMarkerFont = storage.attribute(.font, at: boldOpenOffset, effectiveRange: nil) as? NSFont
            expect((bMarkerFont?.pointSize ?? 14) < 1.0, "Live Preview collapses inactive bold marker")

            // Switch to .source mode: markers remain visible (>= 12pt)
            editor.toggleEditingMode()
            expectEqual(editor.currentEditingMode, .source, "toggleEditingMode flips to .source")
            expectEqual(reportedModes.last, .source, "onEditingModeChanged fired with .source")

            let srcHFont = storage.attribute(.font, at: 0, effectiveRange: nil) as? NSFont
            let srcBFont = storage.attribute(.font, at: boldOpenOffset, effectiveRange: nil) as? NSFont
            expect((srcHFont?.pointSize ?? 0) >= 12.0, "Source mode keeps '# ' visible")
            expect((srcBFont?.pointSize ?? 0) >= 12.0, "Source mode keeps '**' visible")

            // Toggle back to .livePreview
            editor.toggleEditingMode()
            expectEqual(editor.currentEditingMode, .livePreview, "toggleEditingMode flips back to .livePreview")
            expectEqual(reportedModes, [.source, .livePreview], "onEditingModeChanged fired for both toggles")

            // Active line/token reveal in .livePreview
            editor.setSelectedRange(NSRange(location: 3, length: 0))
            let revealedHFont = storage.attribute(.font, at: 0, effectiveRange: nil) as? NSFont
            expect((revealedHFont?.pointSize ?? 0) >= 18, "active heading marker revealed")

            editor.setSelectedRange(NSRange(location: boldOpenOffset + 3, length: 0))
            let revealedBFont = storage.attribute(.font, at: boldOpenOffset, effectiveRange: nil) as? NSFont
            expect((revealedBFont?.pointSize ?? 0) >= 12, "active bold marker revealed")
        } else {
            expect(false, "editor missing textStorage")
        }

        // Toggle checkbox directly
        let boxRange = (editor.string as NSString).range(of: "[ ]")
        expect(editor.toggleCheckboxAtTestingIndex(boxRange), "checkbox toggle succeeded")
        expect(editor.string.contains("- [x] Check me"), "raw Markdown updated to checked box")

        // Kitchen-sink Obsidian note rendered cleanly in BOTH Light and Dark mode
        let kitchenSink = [
            "---",
            "title: Kitchen Sink Lecture",
            "course: CS 229",
            "---",
            "# Heading 1",
            "## Heading 2",
            "### Heading 3",
            "#### Heading 4",
            "##### Heading 5",
            "###### Heading 6",
            "> [!tip]+ Expanded Tip",
            "> Important idea with **bold** and $x_i + y_j$.",
            "> [!warning]- Collapsed Warning",
            "> Hidden detail line.",
            "| Topic | Status | Score |",
            "| :--- | :---: | ---: |",
            "| Linear | Done | 98 |",
            "| Trees | WIP | 85 |",
            "$$",
            "\\nabla J(\\theta) = 0",
            "$$",
            "```swift",
            "func greet(_ name: String) { print(name) }",
            "```",
            "Highlights: ==default== ==🔴Red== ==🟠Orange== ==🟡Yellow== ==🟢Green== ==🔵Blue== ==🟣Purple==",
            "Links: [[Lecture 1]] [[Lecture 2|Prev]] ![[Diagram]] [Docs](https://obsidian.md) [03:45]",
            "Tags: #ml #stanford/cs229 #y2026 %%inline hidden%% ref[^1]",
            "%%",
            "multi-line comment",
            "%%",
            "- [ ] open",
            "- [x] done",
            "- [X] upper done",
            "- [-] cancelled",
            "- [?] question",
            "- [>] forwarded",
            "- [!] important",
            "1) first",
            "[^1]: Footnote explanation.",
        ].joined(separator: "\n")

        editor.string = kitchenSink
        editor.setSelectedRange(NSRange(location: 0, length: 0))
        expectEqual(editor.string, kitchenSink, "kitchen-sink raw Markdown remains lossless")

        for mode in [ObsidianMarkdownNotesTextView.EditingMode.livePreview, .source] {
            editor.editingMode = mode
            for appearanceName in [NSAppearance.Name.aqua, .darkAqua] {
                editor.appearance = NSAppearance(named: appearanceName)
                editor.viewDidChangeEffectiveAppearance()
                editor.layoutSubtreeIfNeeded()
                if let rep = editor.bitmapImageRepForCachingDisplay(in: editor.bounds) {
                    editor.cacheDisplay(in: editor.bounds, to: rep)
                    expect(true, "kitchen-sink rendered cleanly in \(mode.rawValue) / \(appearanceName.rawValue)")
                } else {
                    expect(false, "failed to create bitmap rep in \(mode.rawValue) / \(appearanceName.rawValue)")
                }
            }
        }

        // Test performKeyEquivalent for ⌘B when firstResponder
        editor.editingMode = .livePreview
        window.makeFirstResponder(editor)
        editor.string = "alpha beta"
        editor.setSelectedRange(NSRange(location: 6, length: 4))
        if let cmdB = NSEvent.keyEvent(
            with: .keyDown,
            location: .zero,
            modifierFlags: [.command],
            timestamp: 0,
            windowNumber: window.windowNumber,
            context: nil,
            characters: "b",
            charactersIgnoringModifiers: "b",
            isARepeat: false,
            keyCode: 11
        ) {
            expect(editor.performKeyEquivalent(with: cmdB), "⌘B handled by editor")
            expectEqual(editor.string, "alpha **beta**", "⌘B wrapped selection in bold markers")
        }
    }

    // MARK: - 13. Editing Toolbar Engine & View Tests

    @MainActor
    private static func runEditingToolbarTests() {
        // Heading level setter
        let h1 = ObsidianMarkdownEngine.setHeadingLevel(2, in: "Title", selectedRange: NSRange(location: 0, length: 0))
        expectEqual(apply("Title", h1), "## Title", "setHeadingLevel adds ##")
        let h2 = ObsidianMarkdownEngine.setHeadingLevel(4, in: "## Title", selectedRange: NSRange(location: 4, length: 0))
        expectEqual(apply("## Title", h2), "#### Title", "setHeadingLevel replaces ## with ####")
        let h0 = ObsidianMarkdownEngine.setHeadingLevel(0, in: "#### Title", selectedRange: NSRange(location: 5, length: 0))
        expectEqual(apply("#### Title", h0), "Title", "setHeadingLevel(0) clears heading marker")

        // Block prefix toggles
        let multi = "one\ntwo"
        let bulletOn = ObsidianMarkdownEngine.toggleBlockPrefix(.bullet, in: multi, selectedRange: NSRange(location: 0, length: multi.utf16.count))
        expectEqual(apply(multi, bulletOn), "- one\n- two", "bullet toggle adds - to each line")
        let bulletOff = ObsidianMarkdownEngine.toggleBlockPrefix(.bullet, in: apply(multi, bulletOn), selectedRange: bulletOn.newSelection)
        expectEqual(apply(apply(multi, bulletOn), bulletOff), "one\ntwo", "bullet toggle removes - when all match")

        let orderedOn = ObsidianMarkdownEngine.toggleBlockPrefix(.ordered, in: multi, selectedRange: NSRange(location: 0, length: multi.utf16.count))
        expectEqual(apply(multi, orderedOn), "1. one\n2. two", "ordered toggle numbers lines sequentially")
        let orderedOff = ObsidianMarkdownEngine.toggleBlockPrefix(.ordered, in: apply(multi, orderedOn), selectedRange: orderedOn.newSelection)
        expectEqual(apply(apply(multi, orderedOn), orderedOff), "one\ntwo", "ordered toggle removes numbering")

        let quoteOn = ObsidianMarkdownEngine.toggleBlockPrefix(.blockquote, in: "idea", selectedRange: NSRange(location: 0, length: 0))
        expectEqual(apply("idea", quoteOn), "> idea", "blockquote toggle adds > ")
        let quoteOff = ObsidianMarkdownEngine.toggleBlockPrefix(.blockquote, in: "> idea", selectedRange: NSRange(location: 2, length: 0))
        expectEqual(apply("> idea", quoteOff), "idea", "blockquote toggle removes > ")

        // Highlight colors (wrap, swap, unwrap)
        let hlRed = ObsidianMarkdownEngine.applyHighlightColor(.red, in: "focus", selectedRange: NSRange(location: 0, length: 5))
        let redText = apply("focus", hlRed)
        expectEqual(redText, "==🔴focus==", "red highlight wraps with emoji")
        let hlBlue = ObsidianMarkdownEngine.applyHighlightColor(.blue, in: redText, selectedRange: hlRed.newSelection)
        let blueText = apply(redText, hlBlue)
        expectEqual(blueText, "==🔵focus==", "highlight swaps color emoji cleanly")
        let hlUnwrap = ObsidianMarkdownEngine.applyHighlightColor(.blue, in: blueText, selectedRange: hlBlue.newSelection)
        expectEqual(apply(blueText, hlUnwrap), "focus", "re-applying same highlight color unwraps")

        // Insert callout (empty + wrap selection)
        let coEmpty = ObsidianMarkdownEngine.insertCallout(type: "tip", in: "", selectedRange: NSRange(location: 0, length: 0))
        expectEqual(coEmpty.replacement, "> [!tip] \n> ", "empty insertCallout creates tip scaffold")
        let coWrap = ObsidianMarkdownEngine.insertCallout(type: "warning", in: "line1\nline2", selectedRange: NSRange(location: 0, length: 11))
        expectEqual(apply("line1\nline2", coWrap), "> [!warning] \n> line1\n> line2", "insertCallout wraps selected lines")

        // Active format state
        let stateSample = "## **Bold** `code` ==🟢ok=="
        let boldState = ObsidianMarkdownEngine.activeFormatState(in: stateSample, selectedRange: NSRange(location: 6, length: 0))
        expectEqual(boldState.headingLevel, 2, "activeFormatState detects H2")
        expect(boldState.isBold, "activeFormatState detects bold")
        expect(!boldState.isInlineCode, "activeFormatState does not report code on bold")
        let codeRange = (stateSample as NSString).range(of: "code")
        expect(ObsidianMarkdownEngine.activeFormatState(in: stateSample, selectedRange: codeRange).isInlineCode, "activeFormatState detects inline code")
        let hlRange = (stateSample as NSString).range(of: "ok")
        let hlState = ObsidianMarkdownEngine.activeFormatState(in: stateSample, selectedRange: hlRange)
        expect(hlState.isHighlight && hlState.highlightColor == .green, "activeFormatState detects green highlight")
        let mixedHeading = "## H2\nplain"
        let mixedState = ObsidianMarkdownEngine.activeFormatState(
            in: mixedHeading,
            selectedRange: NSRange(location: 0, length: (mixedHeading as NSString).length)
        )
        expectEqual(mixedState.headingLevel, 0, "mixed heading and paragraph selection is not reported as H2")

        // EditingToolbarMode & EditingToolbarPreferences persistence defaults & round-trip
        let suiteName = "com.tony.lecturenotes.test-toolbar-\(UUID().uuidString)"
        if let testDefaults = UserDefaults(suiteName: suiteName) {
            let s = AppSettings(defaults: testDefaults)
            expectEqual(s.editingToolbarMode, .top, "editingToolbarMode defaults to .top")
            expectEqual(s.editingToolbarPreferences, EditingToolbarPreferences(), "editingToolbarPreferences defaults match struct")
            s.editingToolbarMode = .following
            expectEqual(s.editingToolbarMode, .following, "editingToolbarMode persists .following")
            s.editingToolbarMode = .hidden
            expectEqual(s.editingToolbarMode, .hidden, "editingToolbarMode persists .hidden")

            let custom = EditingToolbarPreferences(
                mode: .top,
                alsoShowFloatingOnSelection: true,
                defaultHighlightColorRaw: "green",
                showUndoRedoGroup: false,
                showHeadingsGroup: true,
                showInlineFormatGroup: false,
                showListsGroup: true,
                showBlocksInsertGroup: false
            )
            s.editingToolbarPreferences = custom
            expectEqual(s.editingToolbarPreferences, custom, "editingToolbarPreferences round-trips all fields")

            s.editingToolbarDefaultHighlightColorRaw = "notAColor"
            expectEqual(s.editingToolbarDefaultHighlightColorRaw, "defaultYellow", "invalid highlight raw value falls back to defaultYellow")
            testDefaults.removePersistentDomain(forName: suiteName)
        }

        // Offscreen MarkdownEditingToolbarView layout & Light/Dark render at normal AND narrow widths
        let dummyActions = MarkdownEditingToolbarActions(
            onUndo: {}, onRedo: {}, onSetHeading: { _ in }, onToggleBold: {}, onToggleItalic: {},
            onToggleStrikethrough: {}, onToggleInlineCode: {}, onApplyHighlight: { _ in },
            onToggleBullet: {}, onToggleOrdered: {}, onToggleChecklist: {}, onOutdent: {}, onIndent: {},
            onToggleBlockquote: {}, onInsertCallout: { _ in }, onInsertLink: {},
            onInsertSnippet: { _ in }, onInsertWikilink: {}, onInsertTimestamp: {}, onChangeToolbarMode: { _ in }
        )
        let toolbarView = MarkdownEditingToolbarView(actions: dummyActions)
        toolbarView.updateActiveState(boldState, canUndo: true, canRedo: false)
        for width in [CGFloat(600), CGFloat(320)] {
            let win = NSWindow(contentRect: NSRect(x: -4000, y: -4000, width: width, height: 60), styleMask: [.titled], backing: .buffered, defer: false)
            guard let cv = win.contentView else { continue }
            cv.addSubview(toolbarView)
            NSLayoutConstraint.activate([
                toolbarView.leadingAnchor.constraint(equalTo: cv.leadingAnchor),
                toolbarView.trailingAnchor.constraint(equalTo: cv.trailingAnchor),
                toolbarView.topAnchor.constraint(equalTo: cv.topAnchor),
            ])
            for appearanceName in [NSAppearance.Name.aqua, .darkAqua] {
                toolbarView.appearance = NSAppearance(named: appearanceName)
                toolbarView.viewDidChangeEffectiveAppearance()
                cv.layoutSubtreeIfNeeded()
                expectEqual(toolbarView.frame.height, MarkdownEditingToolbarView.barHeight, "toolbar height is 34pt at width \(width)")
                if let rep = toolbarView.bitmapImageRepForCachingDisplay(in: toolbarView.bounds) {
                    toolbarView.cacheDisplay(in: toolbarView.bounds, to: rep)
                    expect(true, "toolbar rendered cleanly at width \(width) / \(appearanceName.rawValue)")
                } else {
                    expect(false, "failed to render toolbar at width \(width) / \(appearanceName.rawValue)")
                }
            }
            toolbarView.removeFromSuperview()
        }

        // Floating selection toolbar show/dismiss cycle & child-window attachment
        let parentWin = NSWindow(
            contentRect: NSRect(x: -4000, y: -4000, width: 420, height: 300),
            styleMask: [.titled],
            backing: .buffered,
            defer: false
        )
        parentWin.orderFront(nil)
        let floating = MarkdownFloatingSelectionToolbar(actions: dummyActions)
        expect(!floating.isVisible, "floating toolbar initially hidden")
        expectEqual(floating.panelWindowLevel, .normal, "floating toolbar defaults to normal window level")
        floating.show(above: NSRect(x: -3500, y: -3500, width: 120, height: 18), state: boldState, parentWindow: parentWin)
        expect(floating.isVisible, "floating toolbar visible after show")
        expectEqual(floating.panelWindowLevel, .normal, "floating toolbar matches parent normal window level (not .floating)")
        expect(floating.attachedParentWindow === parentWin, "floating toolbar attaches as child window of editor window")
        floating.dismiss()
        expect(!floating.isVisible, "floating toolbar hidden after dismiss")
        expect(floating.attachedParentWindow == nil, "floating toolbar detaches from parent window on dismiss")
        parentWin.orderOut(nil)

        // Group visibility subsets render cleanly in Light & Dark mode
        let groupSubsets: [(String, EditingToolbarPreferences)] = [
            ("all-off", EditingToolbarPreferences(mode: .top, showUndoRedoGroup: false, showHeadingsGroup: false, showInlineFormatGroup: false, showListsGroup: false, showBlocksInsertGroup: false)),
            ("single-group", EditingToolbarPreferences(mode: .top, showUndoRedoGroup: false, showHeadingsGroup: true, showInlineFormatGroup: false, showListsGroup: false, showBlocksInsertGroup: false)),
            ("alternating", EditingToolbarPreferences(mode: .top, defaultHighlightColorRaw: "blue", showUndoRedoGroup: true, showHeadingsGroup: false, showInlineFormatGroup: true, showListsGroup: false, showBlocksInsertGroup: true)),
        ]
        for (label, prefs) in groupSubsets {
            toolbarView.applyPreferences(prefs)
            let win = NSWindow(contentRect: NSRect(x: -4000, y: -4000, width: 520, height: 60), styleMask: [.titled], backing: .buffered, defer: false)
            guard let cv = win.contentView else { continue }
            cv.addSubview(toolbarView)
            NSLayoutConstraint.activate([
                toolbarView.leadingAnchor.constraint(equalTo: cv.leadingAnchor),
                toolbarView.trailingAnchor.constraint(equalTo: cv.trailingAnchor),
                toolbarView.topAnchor.constraint(equalTo: cv.topAnchor),
            ])
            for appearanceName in [NSAppearance.Name.aqua, .darkAqua] {
                toolbarView.appearance = NSAppearance(named: appearanceName)
                toolbarView.viewDidChangeEffectiveAppearance()
                cv.layoutSubtreeIfNeeded()
                expectEqual(toolbarView.frame.height, MarkdownEditingToolbarView.barHeight, "toolbar height is 34pt for \(label)")
                if let rep = toolbarView.bitmapImageRepForCachingDisplay(in: toolbarView.bounds) {
                    toolbarView.cacheDisplay(in: toolbarView.bounds, to: rep)
                    expect(true, "toolbar rendered cleanly for \(label) / \(appearanceName.rawValue)")
                } else {
                    expect(false, "failed to render toolbar for \(label) / \(appearanceName.rawValue)")
                }
            }
            toolbarView.removeFromSuperview()
        }

        // ⌘⇧H respects editor defaultHighlightColor
        let hlWin = NSWindow(contentRect: NSRect(x: -4000, y: -4000, width: 500, height: 240), styleMask: [.titled], backing: .buffered, defer: false)
        let hlEditor = ObsidianMarkdownNotesTextView(frame: NSRect(x: 0, y: 0, width: 500, height: 240))
        hlEditor.isEditable = true
        hlEditor.isSelectable = true
        hlWin.contentView?.addSubview(hlEditor)
        hlWin.makeFirstResponder(hlEditor)

        hlEditor.defaultHighlightColor = .defaultYellow
        hlEditor.string = "word"
        hlEditor.setSelectedRange(NSRange(location: 0, length: 4))
        if let cmdShiftH = NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: [.command, .shift],
            timestamp: 0, windowNumber: hlWin.windowNumber, context: nil,
            characters: "H", charactersIgnoringModifiers: "h", isARepeat: false, keyCode: 4
        ) {
            expect(hlEditor.performKeyEquivalent(with: cmdShiftH), "⌘⇧H handled for defaultYellow")
            expectEqual(hlEditor.string, "==word==", "⌘⇧H wraps with == for defaultYellow")

            hlEditor.defaultHighlightColor = .green
            hlEditor.string = "word"
            hlEditor.setSelectedRange(NSRange(location: 0, length: 4))
            expect(hlEditor.performKeyEquivalent(with: cmdShiftH), "⌘⇧H handled for green")
            expectEqual(hlEditor.string, "==🟢word==", "⌘⇧H wraps with green highlight emoji")
        }
    }

    // MARK: - 14. Click-to-Type & Focus Regression Tests

    private final class TestPassThroughLabel: NSTextField {
        override func hitTest(_ point: NSPoint) -> NSView? { nil }
    }

    @MainActor
    private static func runClickAndFocusRegressionTests() {
        let window = NSWindow(
            contentRect: NSRect(x: -4000, y: -4000, width: 640, height: 420),
            styleMask: [.titled],
            backing: .buffered,
            defer: false
        )
        guard let cv = window.contentView else {
            expect(false, "regression test window missing contentView")
            return
        }

        let scroll = NSScrollView(frame: NSRect(x: 48, y: 0, width: 560, height: 360))
        scroll.borderType = .noBorder
        scroll.drawsBackground = false
        let editor = ObsidianMarkdownNotesTextView(frame: NSRect(x: 0, y: 0, width: 560, height: 360))
        editor.isEditable = true
        editor.isSelectable = true
        editor.isRichText = false
        editor.floatingSelectionToolbarEnabled = false
        scroll.documentView = editor
        cv.addSubview(scroll)

        // Overlay a pass-through placeholder label over the top of the empty editor
        let placeholder = TestPassThroughLabel(
            wrappingLabelWithString: "Start typing notes in Markdown (# heading, - [ ] task, **bold**)…"
        )
        placeholder.isSelectable = false
        placeholder.frame = NSRect(x: 48, y: 280, width: 540, height: 68)
        cv.addSubview(placeholder)
        cv.layoutSubtreeIfNeeded()

        // 1. Clicking over empty note placeholder hits ObsidianMarkdownNotesTextView (not NSTextField)
        let hitOverPlaceholder = cv.hitTest(NSPoint(x: 100, y: 320))
        expect(hitOverPlaceholder === editor, "hitTest over pass-through placeholder hits ObsidianMarkdownNotesTextView")

        // 2. Toolbar actions called while unfocused promote editor to firstResponder so typing works immediately
        window.makeFirstResponder(nil)
        expect(window.firstResponder !== editor, "editor initially unfocused before toggleBold")
        editor.toggleBold()
        expect(window.firstResponder === editor, "toggleBold promotes editor to window.firstResponder")
        editor.insertText("hello", replacementRange: NSRange(location: NSNotFound, length: 0))
        expectEqual(editor.string, "**hello**", "typing immediately after unfocused toggleBold inserts inside markers")

        editor.string = "Title"
        editor.setSelectedRange(NSRange(location: 0, length: 0))
        window.makeFirstResponder(nil)
        expect(window.firstResponder !== editor, "editor initially unfocused before setHeadingLevel")
        editor.setHeadingLevel(1)
        expect(window.firstResponder === editor, "setHeadingLevel promotes editor to window.firstResponder")
        expectEqual(editor.string, "# Title", "setHeadingLevel transforms line while focusing editor")

        // 3. In .top mode (floatingSelectionToolbarEnabled == false), clicking & selecting never shows floating toolbar
        editor.floatingSelectionToolbarEnabled = false
        editor.string = "Click here to type"
        editor.setSelectedRange(NSRange(location: 0, length: 5))
        if let clickEvent = NSEvent.mouseEvent(
            with: .leftMouseDown,
            location: NSPoint(x: 80, y: 300),
            modifierFlags: [],
            timestamp: 0,
            windowNumber: window.windowNumber,
            context: nil,
            eventNumber: 1,
            clickCount: 1,
            pressure: 1.0
        ), let upEvent = NSEvent.mouseEvent(
            with: .leftMouseUp,
            location: NSPoint(x: 80, y: 300),
            modifierFlags: [],
            timestamp: 0.01,
            windowNumber: window.windowNumber,
            context: nil,
            eventNumber: 2,
            clickCount: 1,
            pressure: 0.0
        ) {
            NSApp.postEvent(upEvent, atStart: false)
            editor.mouseDown(with: clickEvent)
        }
        expect(!editor.isFloatingToolbarVisible, "floating toolbar stays hidden in .top mode on click/select")
        editor.insertText("X", replacementRange: NSRange(location: NSNotFound, length: 0))
        expect(editor.string.contains("X"), "typing after click in .top mode inserts text cleanly")

        // 4. Non-key editor window (e.g., Settings open in front) never shows floating toolbar
        editor.string = "Selected background text"
        editor.setSelectedRange(NSRange(location: 0, length: 8))
        window.makeFirstResponder(editor)
        expect(!window.isKeyWindow, "test window is not key window")
        editor.floatingSelectionToolbarEnabled = true
        expect(!editor.isFloatingToolbarVisible, "floating toolbar does not show when editor window is not key")

        // 5. Window resign-key notification dismisses popovers/floating toolbar cleanly
        NotificationCenter.default.post(name: NSWindow.didResignKeyNotification, object: window)
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.02))
        expect(!editor.isFloatingToolbarVisible, "didResignKeyNotification keeps floating toolbar dismissed")
    }

    // MARK: - 15. M4 Audit Regression Tests

    @MainActor
    private static func runAuditRegressionTests() {
        // M4-01: Math fence with even trailing backslashes (\\$$) or trailing text after $$...$$ must not swallow rest of doc
        let mathEvenBackslash = "$$\n".replacingOccurrences(of: "\n", with: "") + "a \\\\$$\n# Heading After Math"
        let mathDoc1 = ObsidianMarkdownEngine.parse(text: mathEvenBackslash)
        expectEqual(mathDoc1.mathBlocks.count, 1, "M4-01: $$a \\\\$$ parses as single-line math block")
        if case let .heading(level, _, _) = mathDoc1.lines[1].blockKind {
            expectEqual(level, 1, "M4-01: heading after $$a \\\\$$ stays heading")
        } else {
            expect(false, "M4-01: line after $$a \\\\$$ should be heading, got \(mathDoc1.lines[1].blockKind)")
        }

        let mathWithTrailingText = "$$a + b$$ and text\n# Heading After"
        let mathDoc2 = ObsidianMarkdownEngine.parse(text: mathWithTrailingText)
        if case let .heading(level, _, _) = mathDoc2.lines[1].blockKind {
            expectEqual(level, 1, "M4-01: heading after '$$a + b$$ and text' stays heading")
        } else {
            expect(false, "M4-01: line after '$$a + b$$ and text' should be heading, got \(mathDoc2.lines[1].blockKind)")
        }

        // M4-02: Numeric-only tag with trailing slash (#1984/) must be rejected
        let numericSlashDoc = ObsidianMarkdownEngine.parse(text: "Year #1984/ and #y1984/")
        let parsedTags = numericSlashDoc.inlineTokens.compactMap { token -> String? in
            if case let .tag(_, name) = token { return name }
            return nil
        }
        expect(!parsedTags.contains("1984"), "M4-02: #1984/ is rejected as numeric-only tag")
        expect(parsedTags.contains("y1984"), "M4-02: #y1984/ trims trailing slash and keeps y1984")

        // M4-03: Typing third backtick after '`` ' (trailing space) must not corrupt into 4 backticks
        let twoTicksPlusSpace = "`` "
        if let spaceTickEdit = ObsidianMarkdownEngine.autoPairOnTypedChar(
            in: twoTicksPlusSpace,
            selectedRange: NSRange(location: 3, length: 0),
            typed: "`"
        ) {
            let result = apply(twoTicksPlusSpace, spaceTickEdit)
            expect(!result.hasPrefix("````"), "M4-03: typing ` after '`` ' must not produce 4 backticks (got '\(result)')")
        }

        // M4-04: toggleBlockPrefix on mixed selection preserves existing bullet instead of double-prefixing '- - a'
        let mixedBullet = "- a\nb"
        let mixedBulletEdit = ObsidianMarkdownEngine.toggleBlockPrefix(
            .bullet,
            in: mixedBullet,
            selectedRange: NSRange(location: 0, length: mixedBullet.utf16.count)
        )
        expectEqual(apply(mixedBullet, mixedBulletEdit), "- a\n- b", "M4-04: mixed bullet toggle does not double-prefix '- a'")

        let mixedOrdered = "1. a\nb"
        let mixedOrderedEdit = ObsidianMarkdownEngine.toggleBlockPrefix(
            .ordered,
            in: mixedOrdered,
            selectedRange: NSRange(location: 0, length: mixedOrdered.utf16.count)
        )
        expectEqual(apply(mixedOrdered, mixedOrderedEdit), "1. a\n2. b", "M4-04: mixed ordered toggle renumbers cleanly without '1. 1. a'")

        // M4-05: [[|Alias]] with empty target before pipe is rejected
        let emptyWikiTargetDoc = ObsidianMarkdownEngine.parse(text: "Broken [[|Alias]] link")
        let wikiTargets = emptyWikiTargetDoc.inlineTokens.compactMap { token -> String? in
            if case let .wikilink(_, _, _, _, target, _) = token { return target }
            return nil
        }
        expect(wikiTargets.isEmpty, "M4-05: [[|Alias]] with empty target is not parsed as wikilink")

        // M4-06: IME marked text mid-composition keeps editor rendering & click targets safe when textStorage shifts
        let imeWin = NSWindow(
            contentRect: NSRect(x: -4000, y: -4000, width: 520, height: 300),
            styleMask: [.titled],
            backing: .buffered,
            defer: false
        )
        let imeEditor = ObsidianMarkdownNotesTextView(frame: NSRect(x: 0, y: 0, width: 520, height: 300))
        imeWin.contentView = imeEditor
        imeWin.makeFirstResponder(imeEditor)
        imeEditor.string = "\n- [ ] Task item"
        imeEditor.setSelectedRange(NSRange(location: 0, length: 0))
        imeEditor.setMarkedText("中文前缀", selectedRange: NSRange(location: 4, length: 0), replacementRange: NSRange(location: 0, length: 0))
        expect(imeEditor.hasMarkedText(), "M4-06: editor enters IME marked-text state")
        imeWin.layoutIfNeeded()
        if let rep = imeEditor.bitmapImageRepForCachingDisplay(in: imeEditor.bounds) {
            imeEditor.cacheDisplay(in: imeEditor.bounds, to: rep)
            expect(true, "M4-06: drawBackground renders cleanly during IME marked text")
        }
        // Attempting to click where the stale checkbox was before IME prefix must not toggle/corrupt shifted text
        let staleBoxPoint = imeEditor.convert(NSPoint(x: 8, y: 30), to: nil)
        if let clickEv = NSEvent.mouseEvent(
            with: .leftMouseDown, location: staleBoxPoint, modifierFlags: [],
            timestamp: 0, windowNumber: imeWin.windowNumber, context: nil, eventNumber: 1, clickCount: 1, pressure: 1
        ), let upEv = NSEvent.mouseEvent(
            with: .leftMouseUp, location: staleBoxPoint, modifierFlags: [],
            timestamp: 0.01, windowNumber: imeWin.windowNumber, context: nil, eventNumber: 2, clickCount: 1, pressure: 0
        ) {
            NSApp.postEvent(upEv, atStart: false)
            imeEditor.mouseDown(with: clickEv)
        }
        expectEqual(imeEditor.string, "中文前缀\n- [ ] Task item", "M4-06: clicking during IME marked text does not corrupt shifted text")
        let menuDuringIME = imeEditor.menu(for: NSEvent.mouseEvent(
            with: .rightMouseDown, location: NSPoint(x: 10, y: 10), modifierFlags: [],
            timestamp: 0, windowNumber: imeWin.windowNumber, context: nil, eventNumber: 1, clickCount: 1, pressure: 1
        )!)
        expect(menuDuringIME != nil, "M4-06: context menu works during IME marked text")

        // M4-07: Non-editable ObsidianMarkdownNotesTextView must not intercept mutating shortcuts in performKeyEquivalent
        let roWin = NSWindow(
            contentRect: NSRect(x: -4000, y: -4000, width: 400, height: 200),
            styleMask: [.titled],
            backing: .buffered,
            defer: false
        )
        let roEditor = ObsidianMarkdownNotesTextView(frame: NSRect(x: 0, y: 0, width: 400, height: 200))
        roEditor.isEditable = false
        roEditor.isSelectable = true
        roEditor.string = "readonly"
        roEditor.setSelectedRange(NSRange(location: 0, length: 8))
        roWin.contentView = roEditor
        roWin.makeFirstResponder(roEditor)
        if let cmdB = NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: [.command],
            timestamp: 0, windowNumber: roWin.windowNumber, context: nil,
            characters: "b", charactersIgnoringModifiers: "b", isARepeat: false, keyCode: 11
        ) {
            expect(!roEditor.performKeyEquivalent(with: cmdB), "M4-07: read-only editor does not swallow ⌘B in performKeyEquivalent")
            expectEqual(roEditor.string, "readonly", "M4-07: read-only editor text unchanged")
        }

        // M4-08: Alternating hidden toolbar groups never produce adjacent visible dividers
        let dummyActions = MarkdownEditingToolbarActions(
            onUndo: {}, onRedo: {}, onSetHeading: { _ in }, onToggleBold: {}, onToggleItalic: {},
            onToggleStrikethrough: {}, onToggleInlineCode: {}, onApplyHighlight: { _ in },
            onToggleBullet: {}, onToggleOrdered: {}, onToggleChecklist: {}, onOutdent: {}, onIndent: {},
            onToggleBlockquote: {}, onInsertCallout: { _ in }, onInsertLink: {},
            onInsertSnippet: { _ in }, onInsertWikilink: {}, onInsertTimestamp: {}, onChangeToolbarMode: { _ in }
        )
        let divToolbar = MarkdownEditingToolbarView(actions: dummyActions)
        divToolbar.applyPreferences(EditingToolbarPreferences(
            mode: .top,
            showUndoRedoGroup: true,
            showHeadingsGroup: false,
            showInlineFormatGroup: true,
            showListsGroup: false,
            showBlocksInsertGroup: true
        ))
        if let scroll = divToolbar.subviews.first(where: { $0 is NSScrollView }) as? NSScrollView,
           let stack = scroll.documentView?.subviews.first(where: { $0 is NSStackView }) as? NSStackView {
            let visibleDividers = stack.arrangedSubviews.filter { !($0 is NSButton) && !$0.isHidden }
            expectEqual(visibleDividers.count, 2, "M4-08: 3 visible groups separated by 2 dividers (got \(visibleDividers.count))")
        } else {
            expect(false, "M4-08: could not inspect toolbar stack subviews")
        }

        // M4-09: Deallocating floating toolbar detaches child panel from parent window
        let parentHost = NSWindow(
            contentRect: NSRect(x: -4000, y: -4000, width: 420, height: 300),
            styleMask: [.titled],
            backing: .buffered,
            defer: false
        )
        parentHost.orderFront(nil)
        do {
            let ephemeralFloating = MarkdownFloatingSelectionToolbar(actions: dummyActions)
            ephemeralFloating.show(
                above: NSRect(x: -3500, y: -3500, width: 120, height: 18),
                state: ObsidianMarkdownEngine.ActiveFormatState(),
                parentWindow: parentHost
            )
            expectEqual(parentHost.childWindows?.count ?? 0, 1, "M4-09: floating toolbar attached to parentWindow")
        }
        expectEqual(parentHost.childWindows?.count ?? 0, 0, "M4-09: deinit detaches floating toolbar child window")
        parentHost.orderOut(nil)

        // M4-10: MarkdownSummaryRenderer handles escaped backslash before * and CRLF vault header
        let renderedEscaped = MarkdownSummaryRenderer.render(markdown: "\\\\*italic*")
        expectEqual(renderedEscaped.string, "\\italic", "M4-10: \\\\*italic* renders literal backslash + italic text")
        if renderedEscaped.length >= 2,
           let italicFont = renderedEscaped.attribute(.font, at: 1, effectiveRange: nil) as? NSFont {
            expect(NSFontManager.shared.traits(of: italicFont).contains(.italicFontMask), "M4-10: text after \\\\ is italicized")
        } else {
            expect(false, "M4-10: missing italic font attribute")
        }
        let crlfExtracted = MarkdownSummaryRenderer.extractSummary(from: "/tmp/note.md\r\n\r\n## Heading")
        expectEqual(crlfExtracted.vaultPath, "/tmp/note.md", "M4-10: extractSummary handles CRLF separator")
        expectEqual(crlfExtracted.markdown, "## Heading", "M4-10: extractSummary strips CRLF header cleanly")

        // M4-15: CRLF and bare CR line endings preserved cleanly across multi-line editing helpers
        let crlfTwoLines = "one\r\ntwo"
        let crlfDel = ObsidianMarkdownEngine.deleteCurrentLines(in: crlfTwoLines, selectedRange: NSRange(location: 6, length: 0))
        expectEqual(apply(crlfTwoLines, crlfDel), "one", "M4-15: deleteCurrentLines on CRLF removes \\r\\n before final line without leaving dangling \\r")

        let crThreeLines = "one\rtwo\rthree"
        if let crMoveUp = ObsidianMarkdownEngine.moveLines(in: crThreeLines, selectedRange: NSRange(location: 5, length: 0), up: true) {
            expectEqual(apply(crThreeLines, crMoveUp), "two\rone\rthree", "M4-15: moveLines up preserves bare \\r and does not merge lines")
        } else {
            expect(false, "M4-15: expected moveLines up on bare \\r text")
        }
        if let crMoveDown = ObsidianMarkdownEngine.moveLines(in: crThreeLines, selectedRange: NSRange(location: 1, length: 0), up: false) {
            expectEqual(apply(crThreeLines, crMoveDown), "two\rone\rthree", "M4-15: moveLines down preserves bare \\r")
        } else {
            expect(false, "M4-15: expected moveLines down on bare \\r text")
        }

        let crlfList = "a\r\nb"
        if let crlfTab = ObsidianMarkdownEngine.handleTab(in: crlfList, selectedRange: NSRange(location: 0, length: crlfList.utf16.count), isShift: false) {
            expectEqual(apply(crlfList, crlfTab), "  a\r\n  b", "M4-15: handleTab preserves \\r\\n line endings")
        } else {
            expect(false, "M4-15: expected handleTab on CRLF multi-line")
        }
        let crHeading = ObsidianMarkdownEngine.setHeadingLevel(2, in: "a\rb", selectedRange: NSRange(location: 0, length: 3))
        expectEqual(apply("a\rb", crHeading), "## a\r## b", "M4-15: setHeadingLevel handles bare \\r line endings")
        let crCheck = ObsidianMarkdownEngine.toggleCheckboxLines(in: "a\rb", selectedRange: NSRange(location: 0, length: 3))
        expectEqual(apply("a\rb", crCheck), "- [ ] a\r- [ ] b", "M4-15: toggleCheckboxLines handles bare \\r line endings")
        let crBullet = ObsidianMarkdownEngine.toggleBlockPrefix(.bullet, in: "a\rb", selectedRange: NSRange(location: 0, length: 3))
        expectEqual(apply("a\rb", crBullet), "- a\r- b", "M4-15: toggleBlockPrefix handles bare \\r line endings")
        let crCallout = ObsidianMarkdownEngine.insertCallout(type: "note", in: "a\r\nb", selectedRange: NSRange(location: 0, length: 4))
        expectEqual(apply("a\r\nb", crCallout), "> [!note] \r\n> a\r\n> b", "M4-15: insertCallout preserves \\r\\n line endings")

        // M4-16: Multi-line %% comment block closes when %% ends a non-empty line
        let commentEndDoc = ObsidianMarkdownEngine.parse(text: "%%\nsecret text %%\nvisible paragraph")
        expectEqual(commentEndDoc.commentBlocks.count, 1, "M4-16: comment block closes on trailing %%")
        if case .paragraph = commentEndDoc.lines[2].blockKind {
            expect(true, "M4-16: line after 'secret text %%' parses as paragraph")
        } else {
            expect(false, "M4-16: line after 'secret text %%' should be paragraph, got \(commentEndDoc.lines[2].blockKind)")
        }

        // M4-17: Multiple $$...$$ spans on one line are not misclassified as a single .mathFence block
        let multiMathDoc = ObsidianMarkdownEngine.parse(text: "$$a$$ + $$b$$\n# Heading")
        expectEqual(multiMathDoc.mathBlocks.count, 0, "M4-17: '$$a$$ + $$b$$' is not misclassified as a single mathFence block")
        if case .paragraph = multiMathDoc.lines[0].blockKind {
            expect(true, "M4-17: '$$a$$ + $$b$$' stays paragraph")
        } else {
            expect(false, "M4-17: '$$a$$ + $$b$$' should be paragraph, got \(multiMathDoc.lines[0].blockKind)")
        }

        // M4-18: MarkdownSummaryRenderer handles ***bold-italic*** nested inside *italic*
        let nestedItalicBold = MarkdownSummaryRenderer.render(markdown: "*a ***b*** c*")
        expectEqual(nestedItalicBold.string, "a b c", "M4-18: '*a ***b*** c*' strips all marker asterisks cleanly")
        if nestedItalicBold.length == 5 {
            let fontA = nestedItalicBold.attribute(.font, at: 0, effectiveRange: nil) as? NSFont
            let fontB = nestedItalicBold.attribute(.font, at: 2, effectiveRange: nil) as? NSFont
            let fontC = nestedItalicBold.attribute(.font, at: 4, effectiveRange: nil) as? NSFont
            let fm = NSFontManager.shared
            expect(fontA.map { fm.traits(of: $0).contains(.italicFontMask) } ?? false, "M4-18: 'a ' is italic")
            expect(fontB.map { fm.traits(of: $0).contains([.boldFontMask, .italicFontMask]) } ?? false, "M4-18: 'b' is bold+italic")
            expect(fontC.map { fm.traits(of: $0).contains(.italicFontMask) } ?? false, "M4-18: ' c' is italic")
        } else {
            expect(false, "M4-18: unexpected rendered length \(nestedItalicBold.length)")
        }

        // G2C2-01: MarkdownSummaryRenderer handles ***bold-italic*** nested inside **bold** and ***a** b*
        let nestedBoldWithBoldItalic = MarkdownSummaryRenderer.render(markdown: "**a ***b*** c**")
        expectEqual(nestedBoldWithBoldItalic.string, "a b c", "G2C2-01: '**a ***b*** c**' strips all marker asterisks cleanly")
        if nestedBoldWithBoldItalic.length == 5 {
            let fontA = nestedBoldWithBoldItalic.attribute(.font, at: 0, effectiveRange: nil) as? NSFont
            let fontB = nestedBoldWithBoldItalic.attribute(.font, at: 2, effectiveRange: nil) as? NSFont
            let fontC = nestedBoldWithBoldItalic.attribute(.font, at: 4, effectiveRange: nil) as? NSFont
            let fm = NSFontManager.shared
            expect(fontA.map { fm.traits(of: $0).contains(.boldFontMask) && !fm.traits(of: $0).contains(.italicFontMask) } ?? false, "G2C2-01: 'a ' is bold")
            expect(fontB.map { fm.traits(of: $0).contains([.boldFontMask, .italicFontMask]) } ?? false, "G2C2-01: 'b' is bold+italic")
            expect(fontC.map { fm.traits(of: $0).contains(.boldFontMask) && !fm.traits(of: $0).contains(.italicFontMask) } ?? false, "G2C2-01: ' c' is bold")
        }

        let boldThenItalicRun = MarkdownSummaryRenderer.render(markdown: "***a** b*")
        expectEqual(boldThenItalicRun.string, "a b", "G2C2-01: '***a** b*' strips all marker asterisks cleanly")
        if boldThenItalicRun.length == 3 {
            let fontA = boldThenItalicRun.attribute(.font, at: 0, effectiveRange: nil) as? NSFont
            let fontB = boldThenItalicRun.attribute(.font, at: 2, effectiveRange: nil) as? NSFont
            let fm = NSFontManager.shared
            expect(fontA.map { fm.traits(of: $0).contains([.boldFontMask, .italicFontMask]) } ?? false, "G2C2-01: 'a' is bold+italic")
            expect(fontB.map { fm.traits(of: $0).contains(.italicFontMask) && !fm.traits(of: $0).contains(.boldFontMask) } ?? false, "G2C2-01: ' b' is italic")
        }

        // G2C2-02: ObsidianMarkdownEngine / LectureDocumentExporter nested emphasis does not split mid-span *** runs into literal asterisks
        let exportOpts = LectureExportOptions(
            format: .pdf,
            includeNotes: true,
            includeSummary: false,
            includeTranscript: false,
            combineIntoSingleDocument: true,
            includeHeaderMetadata: false,
            includeTimestamps: false
        )
        for (md, expectedPlain) in [("*a ***b*** c*", "My Notes\na b c\n"), ("**a ***b*** c**", "My Notes\na b c\n"), ("***a** b*", "My Notes\na b\n")] {
            let payload = LectureExportPayload(
                title: "Nested",
                spaceName: nil,
                date: Date(),
                durationSeconds: nil,
                notesMarkdown: md,
                summaryMarkdown: "",
                transcriptText: "",
                timedTranscriptSegments: nil
            )
            let exported = LectureDocumentExporter.buildAttributedDocument(payload: payload, sections: [.notes], options: exportOpts)
            expectEqual(exported.string, expectedPlain, "G2C2-02: export '\(md)' strips nested emphasis markers cleanly")
        }
    }
}
