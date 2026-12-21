import AppKit
import Foundation

@main
struct HoverTooltipDelayTests {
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

    static func main() {
        expect(
            HoverTooltipTiming.initialDelayMilliseconds < 1500,
            "hover labels appear sooner than the macOS 1500 ms default"
        )
        expect(
            HoverTooltipTiming.initialDelayMilliseconds >= 250,
            "hover labels still wait briefly so they do not flash while the pointer moves"
        )
        expect(
            HoverTooltipTiming.initialDelayMilliseconds <= 500,
            "hover labels appear within half a second"
        )

        let suiteName = "lecture-notes-hover-tooltip-delay-tests"
        guard let defaults = UserDefaults(suiteName: suiteName) else {
            expect(false, "could not create a defaults suite for tooltip delay")
            exit(1)
        }
        defaults.removePersistentDomain(forName: suiteName)
        HoverTooltipTiming.registerFasterTooltips(defaults: defaults)
        expect(
            defaults.integer(forKey: HoverTooltipTiming.defaultsKey) == HoverTooltipTiming.initialDelayMilliseconds,
            "app registers the shorter tooltip delay before the first hover"
        )
        defaults.removePersistentDomain(forName: suiteName)

        if failed > 0 {
            fputs("FAILED: \(failed) failed, \(passed) passed\n", stderr)
            exit(1)
        }
        print("OK: all \(passed) assertions passed")
    }
}
