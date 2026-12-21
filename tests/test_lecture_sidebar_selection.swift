import AppKit
import Foundation

@main
struct LectureSidebarSelectionTests {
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

    static func main() {
        let visible = ["a", "b", "c", "d"]
        var selection = LectureSidebarSelection()

        selection.click("b", modifiers: [], visibleIDs: visible)
        expectEqual(selection.primaryID, "b", "plain click sets the primary lecture")
        expectEqual(selection.selectedIDs, Set(["b"]), "plain click selects only that lecture")
        expectEqual(selection.anchorID, "b", "plain click sets the range anchor")

        selection.click("d", modifiers: [.command], visibleIDs: visible)
        expectEqual(selection.primaryID, "d", "command-click makes the clicked lecture primary")
        expectEqual(selection.selectedIDs, Set(["b", "d"]), "command-click adds a lecture to the selection")

        selection.click("b", modifiers: [.command], visibleIDs: visible)
        expectEqual(selection.selectedIDs, Set(["d"]), "command-click removes a lecture from the selection")
        expectEqual(selection.primaryID, "d", "removing a non-primary lecture keeps the primary")

        selection.click("d", modifiers: [.command], visibleIDs: visible)
        expectEqual(selection.selectedIDs, Set(["d"]), "command-click cannot clear the last selected lecture")
        expectEqual(selection.primaryID, "d", "the last selected lecture stays primary")

        selection.click("a", modifiers: [], visibleIDs: visible)
        selection.click("c", modifiers: [.shift], visibleIDs: visible)
        expectEqual(selection.selectedIDs, Set(["a", "b", "c"]), "shift-click selects the visible range")
        expectEqual(selection.primaryID, "c", "shift-click makes the clicked lecture primary")
        expectEqual(selection.anchorID, "a", "shift-click keeps the original range anchor")

        selection.click("b", modifiers: [.shift], visibleIDs: visible)
        expectEqual(selection.selectedIDs, Set(["a", "b"]), "a later shift-click rebuilds the range from the anchor")

        selection.click("c", modifiers: [], visibleIDs: visible)
        expectEqual(selection.selectedIDs, Set(["c"]), "plain click collapses a multi-selection")

        selection.replace(primaryID: "b", selectedIDs: ["a", "b", "c"], anchorID: "a")
        selection.prune(visibleIDs: ["b", "c"])
        expectEqual(selection.selectedIDs, Set(["b", "c"]), "prune drops lectures that left the visible list")
        expectEqual(selection.primaryID, "b", "prune keeps a still-visible primary lecture")

        selection.replace(primaryID: "a", selectedIDs: ["a"], anchorID: "a")
        selection.prune(visibleIDs: ["b", "c"])
        expectEqual(selection.selectedIDs, Set<String>(), "prune can clear a selection that is no longer visible")
        expectEqual(selection.primaryID, nil, "prune clears a primary lecture that is no longer visible")

        expectEqual(
            LectureSidebarSelection.encodeDragIDs(["b", "d"]),
            "b\nd",
            "drag payload joins lecture ids"
        )
        expectEqual(
            LectureSidebarSelection.decodeDragIDs("b\nd"),
            ["b", "d"],
            "drag payload restores multiple lecture ids"
        )
        expectEqual(
            LectureSidebarSelection.decodeDragIDs("solo"),
            ["solo"],
            "drag payload still accepts a single lecture id"
        )

        if failed > 0 {
            fputs("FAILED: \(failed) failed, \(passed) passed\n", stderr)
            exit(1)
        }
        print("OK: all \(passed) assertions passed")
    }
}
