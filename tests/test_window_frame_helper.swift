import AppKit
import Foundation

private var passed = 0
private var failed = 0

private func expectEqual<T: Equatable>(
    _ actual: T,
    _ expected: T,
    _ message: String,
    file: String = #file,
    line: Int = #line
) {
    if actual == expected {
        passed += 1
    } else {
        failed += 1
        print("FAIL [\(file):\(line)] \(message): expected \(expected), got \(actual)")
    }
}

private func expectApprox(
    _ actual: CGFloat,
    _ expected: CGFloat,
    _ message: String,
    tolerance: CGFloat = 0.001,
    file: String = #file,
    line: Int = #line
) {
    if abs(actual - expected) <= tolerance {
        passed += 1
    } else {
        failed += 1
        print("FAIL [\(file):\(line)] \(message): expected \(expected), got \(actual)")
    }
}

@main
struct TestWindowFrameHelper {
    static func main() {
        let visible = NSRect(x: 0, y: 25, width: 1440, height: 875)

        // 1. Right drawer opening (anchorRightEdge: false) grows rightward and preserves topY
        do {
            let current = NSRect(x: 300, y: 200, width: 600, height: 600)
            let result = WindowFrameHelper.clampedFrameForSideToggle(
                currentFrame: current,
                opening: true,
                paneWidth: 280,
                otherOpenPaneWidth: 0,
                minCanvasWidth: 420,
                visibleFrame: visible,
                anchorRightEdge: false
            )
            expectApprox(result.origin.x, 300, "right open keeps minX")
            expectApprox(result.width, 880, "right open adds paneWidth")
            expectApprox(result.maxY, current.maxY, "right open preserves topY")
            expectApprox(result.height, 600, "right open preserves height")
        }

        // 2. Right drawer closing shrinks rightward (keeps minX)
        do {
            let current = NSRect(x: 300, y: 200, width: 880, height: 600)
            let result = WindowFrameHelper.clampedFrameForSideToggle(
                currentFrame: current,
                opening: false,
                paneWidth: 280,
                otherOpenPaneWidth: 0,
                minCanvasWidth: 420,
                visibleFrame: visible,
                anchorRightEdge: false
            )
            expectApprox(result.origin.x, 300, "right close keeps minX")
            expectApprox(result.width, 600, "right close subtracts paneWidth")
            expectApprox(result.maxY, current.maxY, "right close preserves topY")
        }

        // 3. Left sidebar opening (anchorRightEdge: true) grows leftward, keeping maxX steady
        do {
            let current = NSRect(x: 400, y: 150, width: 600, height: 650)
            let result = WindowFrameHelper.clampedFrameForSideToggle(
                currentFrame: current,
                opening: true,
                paneWidth: 248,
                otherOpenPaneWidth: 0,
                minCanvasWidth: 420,
                visibleFrame: visible,
                anchorRightEdge: true
            )
            expectApprox(result.maxX, current.maxX, "left open anchors maxX")
            expectApprox(result.origin.x, 152, "left open shifts minX left by paneWidth")
            expectApprox(result.width, 848, "left open adds paneWidth")
            expectApprox(result.maxY, current.maxY, "left open preserves topY")
        }

        // 4. Left sidebar closing (anchorRightEdge: true) shrinks leftward, keeping maxX steady
        do {
            let current = NSRect(x: 152, y: 150, width: 848, height: 650)
            let result = WindowFrameHelper.clampedFrameForSideToggle(
                currentFrame: current,
                opening: false,
                paneWidth: 248,
                otherOpenPaneWidth: 0,
                minCanvasWidth: 420,
                visibleFrame: visible,
                anchorRightEdge: true
            )
            expectApprox(result.maxX, current.maxX, "left close anchors maxX")
            expectApprox(result.origin.x, 400, "left close shifts minX right by paneWidth")
            expectApprox(result.width, 600, "left close subtracts paneWidth")
            expectApprox(result.maxY, current.maxY, "left close preserves topY")
        }

        // 5. Left sidebar opening near left screen edge clamps to visibleFrame.minX
        do {
            let current = NSRect(x: 80, y: 150, width: 600, height: 650)
            let result = WindowFrameHelper.clampedFrameForSideToggle(
                currentFrame: current,
                opening: true,
                paneWidth: 248,
                otherOpenPaneWidth: 0,
                minCanvasWidth: 420,
                visibleFrame: visible,
                anchorRightEdge: true
            )
            expectApprox(result.origin.x, visible.minX, "left open clamps to visibleFrame.minX")
            expectApprox(result.width, 848, "left open still widens window")
            expectApprox(result.maxY, current.maxY, "left open near edge preserves topY")
        }

        // 6. Right drawer opening near right screen edge shifts left to stay within visibleFrame
        do {
            let current = NSRect(x: 780, y: 150, width: 600, height: 650)
            let result = WindowFrameHelper.clampedFrameForSideToggle(
                currentFrame: current,
                opening: true,
                paneWidth: 280,
                otherOpenPaneWidth: 0,
                minCanvasWidth: 420,
                visibleFrame: visible,
                anchorRightEdge: false
            )
            expectApprox(result.maxX, visible.maxX, "right open clamps to visibleFrame.maxX")
            expectApprox(result.width, 880, "right open still widens window")
            expectApprox(result.origin.x, 560, "right open shifts left when hitting right edge")
        }

        // 7. Enforces minAllowedWidth with otherOpenPaneWidth when opening (clamps to minX when hitting left edge)
        do {
            let current = NSRect(x: 400, y: 150, width: 500, height: 600)
            let result = WindowFrameHelper.clampedFrameForSideToggle(
                currentFrame: current,
                opening: true,
                paneWidth: 248,
                otherOpenPaneWidth: 280,
                minCanvasWidth: 420,
                visibleFrame: visible,
                anchorRightEdge: true
            )
            // minAllowed = 420 + 280 + 248 = 948 > 500 + 248 = 748; maxX 900 - 948 < 0 so clamps minX to 0
            expectApprox(result.width, 948, "respects minCanvasWidth + otherOpenPaneWidth + paneWidth")
            expectApprox(result.origin.x, visible.minX, "clamps minX to visibleFrame.minX when minAllowed exceeds maxX")
        }

        // 7b. Enforces minAllowedWidth and still anchors right edge when there is room on the left
        do {
            let current = NSRect(x: 600, y: 150, width: 500, height: 600)
            let result = WindowFrameHelper.clampedFrameForSideToggle(
                currentFrame: current,
                opening: true,
                paneWidth: 248,
                otherOpenPaneWidth: 280,
                minCanvasWidth: 420,
                visibleFrame: visible,
                anchorRightEdge: true
            )
            expectApprox(result.width, 948, "respects minCanvasWidth + otherOpenPaneWidth + paneWidth with room")
            expectApprox(result.maxX, current.maxX, "anchors right edge when room allows")
            expectApprox(result.origin.x, 152, "shifts left edge to maxX - newWidth")
        }

        // 8. Enforces minAllowedWidth with otherOpenPaneWidth when closing
        do {
            let current = NSRect(x: 200, y: 150, width: 800, height: 600)
            let result = WindowFrameHelper.clampedFrameForSideToggle(
                currentFrame: current,
                opening: false,
                paneWidth: 248,
                otherOpenPaneWidth: 280,
                minCanvasWidth: 420,
                visibleFrame: visible,
                anchorRightEdge: false
            )
            // rawWidth = 552, minAllowed = 420 + 280 = 700
            expectApprox(result.width, 700, "close respects minCanvasWidth + otherOpenPaneWidth")
        }

        // 9. Narrow visibleFrame caps width and height safely and preserves topY clamped
        do {
            let narrow = NSRect(x: 100, y: 50, width: 640, height: 500)
            let current = NSRect(x: 150, y: 100, width: 600, height: 620)
            let result = WindowFrameHelper.clampedFrameForSideToggle(
                currentFrame: current,
                opening: true,
                paneWidth: 248,
                otherOpenPaneWidth: 280,
                minCanvasWidth: 420,
                visibleFrame: narrow,
                anchorRightEdge: true
            )
            expectApprox(result.width, 640, "narrow frame clamps width to visibleFrame.width")
            expectApprox(result.height, 500, "narrow frame clamps height to visibleFrame.height")
            expectApprox(result.origin.x, 100, "narrow frame clamps minX")
            expectApprox(result.origin.y, 50, "narrow frame clamps minY")
            expectApprox(result.maxY, 550, "narrow frame fits within visibleFrame.maxY")
        }

        // 10. clampedPaneWidth respects min, max, and available window space minus other pane
        expectApprox(
            WindowFrameHelper.clampedPaneWidth(
                proposed: 120,
                windowWidth: 1200,
                otherOpenPaneWidth: 280,
                minCanvasWidth: 420,
                minPaneWidth: 210,
                maxPaneWidth: 380
            ),
            210,
            "clampedPaneWidth enforces minPaneWidth"
        )
        expectApprox(
            WindowFrameHelper.clampedPaneWidth(
                proposed: 500,
                windowWidth: 1200,
                otherOpenPaneWidth: 280,
                minCanvasWidth: 420,
                minPaneWidth: 210,
                maxPaneWidth: 380
            ),
            380,
            "clampedPaneWidth enforces maxPaneWidth"
        )
        expectApprox(
            WindowFrameHelper.clampedPaneWidth(
                proposed: 360,
                windowWidth: 1000,
                otherOpenPaneWidth: 280,
                minCanvasWidth: 420,
                minPaneWidth: 210,
                maxPaneWidth: 380
            ),
            300,
            "clampedPaneWidth enforces available width (1000 - 420 - 280 = 300)"
        )
        expectApprox(
            WindowFrameHelper.clampedPaneWidth(
                proposed: 300,
                windowWidth: 700,
                otherOpenPaneWidth: 280,
                minCanvasWidth: 420,
                minPaneWidth: 210,
                maxPaneWidth: 380
            ),
            210,
            "clampedPaneWidth floors available at minPaneWidth when window is very narrow"
        )

        // 11. Sanity check theme constants resolve non-nil CGColors
        expectEqual(MainWindowTheme.bgTimestampLink.alphaComponent > 0, true, "bgTimestampLink visible")
        expectEqual(MainWindowTheme.accentLinkText.alphaComponent > 0, true, "accentLinkText visible")
        expectEqual(MainWindowTheme.bgLiveCard.alphaComponent > 0, true, "bgLiveCard visible")
        expectEqual(MainWindowTheme.borderLiveCard.alphaComponent > 0, true, "borderLiveCard visible")

        // 11b. Opening a side pane on a 1280-wide display stays inside the visible frame
        do {
            let narrow = NSRect(x: 0, y: 72, width: 1280, height: 698)
            let current = NSRect(x: 0, y: 80, width: 1280, height: 690)
            let opened = WindowFrameHelper.clampedFrameForSideToggle(
                currentFrame: current,
                opening: true,
                paneWidth: 320,
                otherOpenPaneWidth: 640,
                minCanvasWidth: 540,
                visibleFrame: narrow,
                anchorRightEdge: false
            )
            expectApprox(opened.width, 1280, "summary open stays within a 1280-wide display")
            expectApprox(opened.maxX, narrow.maxX, "summary open does not overflow the right edge")
            let closed = WindowFrameHelper.clampedFrameForSideToggle(
                currentFrame: opened,
                opening: false,
                paneWidth: 260,
                otherOpenPaneWidth: 640,
                minCanvasWidth: 540,
                visibleFrame: narrow,
                anchorRightEdge: false
            )
            expectEqual(closed.width <= 1280, true, "summary close stays within the display")
        }

        // 12. Existing clampedFrameForDrawerToggle and clampedDrawerWidth remain intact
        do {
            let legacy = WindowFrameHelper.clampedFrameForDrawerToggle(
                currentFrame: NSRect(x: 100, y: 100, width: 600, height: 500),
                opening: true,
                drawerWidth: 280,
                minCanvasWidth: 420,
                visibleFrame: visible
            )
            expectApprox(legacy.width, 880, "legacy clampedFrameForDrawerToggle intact")
            expectApprox(
                WindowFrameHelper.clampedDrawerWidth(
                    proposed: 400,
                    windowWidth: 900,
                    minCanvasWidth: 420,
                    minDrawerWidth: 220,
                    maxDrawerWidth: 640
                ),
                400,
                "legacy clampedDrawerWidth intact"
            )
        }

        // 13. Non-finite (NaN / Inf) inputs do not propagate NaN/Inf into returned NSRect or CGFloat
        do {
            let nanFrame = NSRect(x: CGFloat.nan, y: CGFloat.infinity, width: CGFloat.nan, height: -CGFloat.infinity)
            let nanVisible = NSRect(x: CGFloat.nan, y: 25, width: 1440, height: CGFloat.infinity)
            let r1 = WindowFrameHelper.clampedFrameForDrawerToggle(
                currentFrame: nanFrame,
                opening: true,
                drawerWidth: .nan,
                minCanvasWidth: .infinity,
                visibleFrame: nanVisible
            )
            expectEqual(r1.origin.x.isFinite && r1.origin.y.isFinite && r1.width.isFinite && r1.height.isFinite, true,
                        "clampedFrameForDrawerToggle sanitizes NaN/Inf inputs")

            let r2 = WindowFrameHelper.clampedFrameForSideToggle(
                currentFrame: nanFrame,
                opening: false,
                paneWidth: .nan,
                otherOpenPaneWidth: .infinity,
                minCanvasWidth: .nan,
                visibleFrame: visible,
                anchorRightEdge: true
            )
            expectEqual(r2.origin.x.isFinite && r2.origin.y.isFinite && r2.width.isFinite && r2.height.isFinite, true,
                        "clampedFrameForSideToggle sanitizes NaN/Inf inputs")

            let w1 = WindowFrameHelper.clampedDrawerWidth(
                proposed: .nan,
                windowWidth: .infinity,
                minCanvasWidth: .nan,
                minDrawerWidth: 220,
                maxDrawerWidth: 640
            )
            expectEqual(w1.isFinite && w1 >= 220 && w1 <= 640, true, "clampedDrawerWidth sanitizes NaN/Inf inputs")

            let w2 = WindowFrameHelper.clampedPaneWidth(
                proposed: .infinity,
                windowWidth: .nan,
                otherOpenPaneWidth: .nan,
                minCanvasWidth: .infinity,
                minPaneWidth: 210,
                maxPaneWidth: 380
            )
            expectEqual(w2.isFinite && w2 >= 210 && w2 <= 380, true, "clampedPaneWidth sanitizes NaN/Inf inputs")
        }

        print("WindowFrameHelper tests: \(passed) passed, \(failed) failed")
        if failed > 0 {
            exit(1)
        }
    }
}
