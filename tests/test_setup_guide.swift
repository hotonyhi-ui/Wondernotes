import AppKit
import Foundation

@main
enum SetupGuideTests {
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

    @MainActor
    static func main() {
        // 1. Test-environment suppression
        expect(!SetupGuideLogic.shouldSuppressFirstRun(environment: [:]), "empty env does not suppress first-run")
        expect(
            SetupGuideLogic.shouldSuppressFirstRun(environment: ["LECTURE_NOTES_AUTOSTART": "1"]),
            "LECTURE_NOTES_AUTOSTART=1 suppresses first-run"
        )
        expect(
            !SetupGuideLogic.shouldSuppressFirstRun(environment: ["LECTURE_NOTES_AUTOSTART": "0"]),
            "LECTURE_NOTES_AUTOSTART=0 does not suppress first-run"
        )
        for key in SetupGuideLogic.testEnvironmentKeys {
            expect(
                SetupGuideLogic.shouldSuppressFirstRun(environment: [key: "1"]),
                "\(key) suppresses first-run"
            )
        }

        // 2. Initial step selection
        expect(
            SetupGuideLogic.initialStep(for: .firstRunWelcome, permissionGranted: false) == .permission,
            "firstRunWelcome starts on permission step when denied"
        )
        expect(
            SetupGuideLogic.initialStep(for: .firstRunWelcome, permissionGranted: true)
                == .notesFolder(permissionConfirmed: true),
            "firstRunWelcome resumes on notesFolder step when permission is already granted"
        )
        expect(
            SetupGuideLogic.initialStep(for: .recordingPermissionRequired(startRecordingAfterGrant: true), permissionGranted: false)
                == .permission,
            "recordingPermissionRequired starts on permission step when denied"
        )
        expect(
            SetupGuideLogic.initialStep(for: .recordingPermissionRequired(startRecordingAfterGrant: false), permissionGranted: true)
                == .permission,
            "recordingPermissionRequired stays on permission step when granted"
        )

        // 3. First-run skip flow
        do {
            var results: [SetupGuideResult] = []
            let env = ScreenRecordingPermissionEnvironment(
                isGranted: { false },
                requestAccess: { false },
                openSystemSettings: {}
            )
            let controller = SetupGuideSheetController(
                mode: .firstRunWelcome,
                permissionEnv: env,
                defaultNotesFolderPath: "/tmp/DefaultNotes",
                detectedCloudFolder: nil,
                onComplete: { results.append($0) }
            )
            expect(controller.currentStep == .permission, "skip flow starts on permission")
            controller.triggerSkipOrCancel()
            expect(
                controller.currentStep == .notesFolder(permissionConfirmed: false),
                "skip moves to notesFolder without confirming permission"
            )
            expect(results.isEmpty, "skip does not prematurely complete first run")
            controller.triggerChooseDefaultFolder()
            expect(
                results == [.completedFirstRun(notesFolderPath: "/tmp/DefaultNotes")],
                "choosing default folder completes first run with default path"
            )
        }

        // 4. First-run live grant flow
        do {
            var granted = false
            var requestCount = 0
            var openSettingsCount = 0
            var results: [SetupGuideResult] = []
            let env = ScreenRecordingPermissionEnvironment(
                isGranted: { granted },
                requestAccess: {
                    requestCount += 1
                    return granted
                },
                openSystemSettings: { openSettingsCount += 1 }
            )
            let controller = SetupGuideSheetController(
                mode: .firstRunWelcome,
                permissionEnv: env,
                defaultNotesFolderPath: "/tmp/DefaultNotes",
                detectedCloudFolder: nil,
                onComplete: { results.append($0) }
            )
            controller.triggerAllowAndOpenSettings()
            expect(requestCount == 1, "Allow & Open calls requestAccess once")
            expect(openSettingsCount == 1, "Allow & Open calls openSystemSettings once")
            expect(controller.currentStep == .permission, "remains on permission while still denied")

            granted = true
            controller.handleAppDidBecomeActiveForTesting()
            expect(
                controller.currentStep == .notesFolder(permissionConfirmed: true),
                "becoming active after granting advances to notesFolder with confirmation"
            )
            expect(results.isEmpty, "advancing to step 2 does not dismiss sheet")
        }

        // 5. Cloud folder, custom folder, and single-fire guarantee
        do {
            let cloudURL = URL(fileURLWithPath: "/tmp/GoogleDrive", isDirectory: true)
            let cloud = DetectedCloudFolder(provider: .googleDrive, url: cloudURL)
            let expectedCloudPath = NotesDestination.suggestedNotesFolder(in: cloudURL).path
            var results: [SetupGuideResult] = []
            let env = ScreenRecordingPermissionEnvironment(
                isGranted: { true },
                requestAccess: { true },
                openSystemSettings: {}
            )
            let controller = SetupGuideSheetController(
                mode: .firstRunWelcome,
                permissionEnv: env,
                defaultNotesFolderPath: "/tmp/DefaultNotes",
                detectedCloudFolder: cloud,
                onComplete: { results.append($0) }
            )
            expect(
                controller.currentStep == .notesFolder(permissionConfirmed: true),
                "starts on step 2 when permission already granted"
            )
            controller.triggerChooseCloudFolder()
            controller.triggerChooseDefaultFolder()
            controller.triggerChooseCustomFolder()
            expect(
                results == [.completedFirstRun(notesFolderPath: expectedCloudPath)],
                "cloud choice emits suggested folder path and onComplete fires only once"
            )
        }

        do {
            var results: [SetupGuideResult] = []
            let env = ScreenRecordingPermissionEnvironment(
                isGranted: { true },
                requestAccess: { true },
                openSystemSettings: {}
            )
            let controller = SetupGuideSheetController(
                mode: .firstRunWelcome,
                permissionEnv: env,
                defaultNotesFolderPath: "/tmp/DefaultNotes",
                detectedCloudFolder: nil,
                onComplete: { results.append($0) }
            )
            controller.triggerChooseCustomFolder()
            expect(results == [.chooseCustomNotesFolder], "custom folder choice emits chooseCustomNotesFolder")
        }

        // 6. Just-in-time recording permission flow (startRecordingAfterGrant: true)
        do {
            var granted = false
            var results: [SetupGuideResult] = []
            let env = ScreenRecordingPermissionEnvironment(
                isGranted: { granted },
                requestAccess: { granted },
                openSystemSettings: {}
            )
            let controller = SetupGuideSheetController(
                mode: .recordingPermissionRequired(startRecordingAfterGrant: true),
                permissionEnv: env,
                onComplete: { results.append($0) }
            )
            controller.triggerCheckAgain()
            expect(results.isEmpty, "Check Again while denied does not complete")

            granted = true
            controller.triggerCheckAgain()
            expect(
                results == [.permissionGranted(shouldStartRecording: true)],
                "Check Again after grant emits permissionGranted(shouldStartRecording: true)"
            )
        }

        do {
            var granted = false
            var results: [SetupGuideResult] = []
            let env = ScreenRecordingPermissionEnvironment(
                isGranted: { granted },
                requestAccess: { granted },
                openSystemSettings: {}
            )
            let controller = SetupGuideSheetController(
                mode: .recordingPermissionRequired(startRecordingAfterGrant: true),
                permissionEnv: env,
                onComplete: { results.append($0) }
            )
            granted = true
            controller.handleAppDidBecomeActiveForTesting()
            expect(
                results == [.permissionGranted(shouldStartRecording: true)],
                "becoming active after grant emits permissionGranted(shouldStartRecording: true)"
            )
        }

        do {
            var results: [SetupGuideResult] = []
            let env = ScreenRecordingPermissionEnvironment(
                isGranted: { false },
                requestAccess: { false },
                openSystemSettings: {}
            )
            let controller = SetupGuideSheetController(
                mode: .recordingPermissionRequired(startRecordingAfterGrant: true),
                permissionEnv: env,
                onComplete: { results.append($0) }
            )
            controller.triggerSkipOrCancel()
            expect(results == [.dismissed], "Not Now dismisses recording permission sheet")
        }

        // 7. Help-menu permission guide flow (startRecordingAfterGrant: false)
        do {
            var results: [SetupGuideResult] = []
            let env = ScreenRecordingPermissionEnvironment(
                isGranted: { true },
                requestAccess: { true },
                openSystemSettings: {}
            )
            let controller = SetupGuideSheetController(
                mode: .recordingPermissionRequired(startRecordingAfterGrant: false),
                permissionEnv: env,
                onComplete: { results.append($0) }
            )
            controller.handleAppDidBecomeActiveForTesting()
            expect(results.isEmpty, "Help-menu sheet does not auto-dismiss on activation when already granted")
            controller.triggerSkipOrCancel()
            expect(results == [.dismissed], "Help-menu sheet dismisses cleanly on triggerSkipOrCancel")
        }

        print("SetupGuideTests: \(passed) passed, \(failed) failed")
        if failed > 0 {
            exit(1)
        }
    }
}
