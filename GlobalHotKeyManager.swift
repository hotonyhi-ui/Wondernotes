import Carbon
import Foundation

struct HotKeyRegistrationStatus: Equatable {
    var scratchpad: Bool
    var pause: Bool
    var stop: Bool
}

final class GlobalHotKeyManager {
    static let pauseKeyCode: UInt32 = 35
    static let stopKeyCode: UInt32 = 1
    static let recordingModifiers: UInt32 = UInt32(controlKey | optionKey)
    static let scratchpadKeyCode: UInt32 = UInt32(kVK_ANSI_N)
    static let scratchpadModifiers: UInt32 = UInt32(controlKey | optionKey)

    private static let hotKeySignature: OSType = 0x4C4E484B // "LNHK"
    private static let pauseHotKeyID: UInt32 = 1
    private static let stopHotKeyID: UInt32 = 2
    private static let scratchpadHotKeyID: UInt32 = 3

    private(set) var isRegistered: Bool = false
    private(set) var isScratchpadHotKeyRegistered: Bool = false
    private(set) var isPauseRegistered: Bool = false
    private(set) var isStopRegistered: Bool = false
    private(set) var eventHandlerInstallCountForTesting: Int = 0

    private final class CallbackContext {
        weak var manager: GlobalHotKeyManager?
        init(manager: GlobalHotKeyManager) {
            self.manager = manager
        }
    }

    private var eventHandlerRef: EventHandlerRef?
    private var eventHandlerContext: Unmanaged<CallbackContext>?
    private var pauseHotKeyRef: EventHotKeyRef?
    private var stopHotKeyRef: EventHotKeyRef?
    private var scratchpadHotKeyRef: EventHotKeyRef?
    private var onPause: (() -> Void)?
    private var onStop: (() -> Void)?
    private var onToggleScratchpad: (() -> Void)?

    private func ensureEventHandlerInstalled() -> Bool {
        if eventHandlerRef != nil {
            return true
        }

        var eventType = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )
        let context = CallbackContext(manager: self)
        let retainedContext = Unmanaged.passRetained(context)
        let userData = retainedContext.toOpaque()
        eventHandlerInstallCountForTesting += 1
        var handlerRef: EventHandlerRef?
        let handlerStatus = InstallEventHandler(
            GetApplicationEventTarget(),
            { _, event, userData -> OSStatus in
                guard let event, let userData else {
                    return OSStatus(eventNotHandledErr)
                }
                let context = Unmanaged<CallbackContext>.fromOpaque(userData).takeUnretainedValue()
                guard let manager = context.manager else {
                    return OSStatus(eventNotHandledErr)
                }
                var hotKeyID = EventHotKeyID()
                let paramStatus = GetEventParameter(
                    event,
                    EventParamName(kEventParamDirectObject),
                    EventParamType(typeEventHotKeyID),
                    nil,
                    MemoryLayout<EventHotKeyID>.size,
                    nil,
                    &hotKeyID
                )
                guard paramStatus == noErr, hotKeyID.signature == GlobalHotKeyManager.hotKeySignature else {
                    return OSStatus(eventNotHandledErr)
                }

                switch hotKeyID.id {
                case GlobalHotKeyManager.pauseHotKeyID:
                    DispatchQueue.main.async { [weak manager] in
                        manager?.onPause?()
                    }
                    return noErr
                case GlobalHotKeyManager.stopHotKeyID:
                    DispatchQueue.main.async { [weak manager] in
                        manager?.onStop?()
                    }
                    return noErr
                case GlobalHotKeyManager.scratchpadHotKeyID:
                    DispatchQueue.main.async { [weak manager] in
                        manager?.onToggleScratchpad?()
                    }
                    return noErr
                default:
                    return OSStatus(eventNotHandledErr)
                }
            },
            1,
            &eventType,
            userData,
            &handlerRef
        )

        guard handlerStatus == noErr, let handlerRef else {
            retainedContext.release()
            return false
        }
        eventHandlerRef = handlerRef
        eventHandlerContext = retainedContext
        return true
    }

    private static func teardownCarbonHandles(
        hotKeyRefs: [EventHotKeyRef],
        eventHandlerRef: EventHandlerRef?,
        context: Unmanaged<CallbackContext>?
    ) {
        let perform = {
            for ref in hotKeyRefs {
                UnregisterEventHotKey(ref)
            }
            if let eventHandlerRef {
                RemoveEventHandler(eventHandlerRef)
            }
            context?.release()
        }
        if Thread.isMainThread {
            perform()
        } else {
            DispatchQueue.main.async(execute: perform)
        }
    }

    private func removeEventHandlerIfUnused() {
        guard !isRegistered, !isScratchpadHotKeyRegistered, eventHandlerRef != nil || eventHandlerContext != nil else {
            return
        }
        let handlerRef = eventHandlerRef
        let context = eventHandlerContext
        eventHandlerRef = nil
        eventHandlerContext = nil
        Self.teardownCarbonHandles(hotKeyRefs: [], eventHandlerRef: handlerRef, context: context)
    }

    @discardableResult
    func registerScratchpadHotKey(
        binding: HotKeyBinding = .defaultScratchpad,
        onToggle: @escaping () -> Void
    ) -> Bool {
        unregisterScratchpadHotKey()

        guard binding.enabled else {
            return true
        }
        guard HotKeyBinding.isValid(keyCode: binding.keyCode, carbonModifiers: binding.carbonModifiers) else {
            return false
        }

        self.onToggleScratchpad = onToggle

        guard ensureEventHandlerInstalled() else {
            unregisterScratchpadHotKey()
            return false
        }

        var scratchpadRef: EventHotKeyRef?
        let scratchpadID = EventHotKeyID(signature: Self.hotKeySignature, id: Self.scratchpadHotKeyID)
        let scratchpadStatus = RegisterEventHotKey(
            binding.keyCode,
            binding.carbonModifiers,
            scratchpadID,
            GetApplicationEventTarget(),
            0,
            &scratchpadRef
        )
        guard scratchpadStatus == noErr, let scratchpadRef else {
            unregisterScratchpadHotKey()
            return false
        }
        scratchpadHotKeyRef = scratchpadRef
        isScratchpadHotKeyRegistered = true
        return true
    }

    func unregisterScratchpadHotKey() {
        var refs: [EventHotKeyRef] = []
        if let scratchpadHotKeyRef {
            refs.append(scratchpadHotKeyRef)
            self.scratchpadHotKeyRef = nil
        }
        onToggleScratchpad = nil
        isScratchpadHotKeyRegistered = false

        var handlerRef: EventHandlerRef?
        var context: Unmanaged<CallbackContext>?
        if !isRegistered {
            handlerRef = eventHandlerRef
            context = eventHandlerContext
            eventHandlerRef = nil
            eventHandlerContext = nil
        }
        if !refs.isEmpty || handlerRef != nil || context != nil {
            Self.teardownCarbonHandles(hotKeyRefs: refs, eventHandlerRef: handlerRef, context: context)
        }
    }

    @discardableResult
    func registerRecordingHotKeys(
        pauseBinding: HotKeyBinding = .defaultPause,
        stopBinding: HotKeyBinding = .defaultStop,
        onPause: @escaping () -> Void,
        onStop: @escaping () -> Void
    ) -> Bool {
        unregisterRecordingHotKeys()

        if !pauseBinding.enabled && !stopBinding.enabled {
            isPauseRegistered = false
            isStopRegistered = false
            isRegistered = false
            return true
        }

        let pauseValid = HotKeyBinding.isValid(keyCode: pauseBinding.keyCode, carbonModifiers: pauseBinding.carbonModifiers)
        let stopValid = HotKeyBinding.isValid(keyCode: stopBinding.keyCode, carbonModifiers: stopBinding.carbonModifiers)
        let pauseEnabledAndValid = pauseBinding.enabled && pauseValid
        let stopEnabledAndValid = stopBinding.enabled && stopValid
        guard pauseEnabledAndValid || stopEnabledAndValid else {
            return false
        }

        guard ensureEventHandlerInstalled() else {
            unregisterRecordingHotKeys()
            return false
        }

        if pauseEnabledAndValid {
            var pauseRef: EventHotKeyRef?
            let pauseID = EventHotKeyID(signature: Self.hotKeySignature, id: Self.pauseHotKeyID)
            let pauseStatus = RegisterEventHotKey(
                pauseBinding.keyCode,
                pauseBinding.carbonModifiers,
                pauseID,
                GetApplicationEventTarget(),
                0,
                &pauseRef
            )
            if pauseStatus == noErr, let pauseRef {
                pauseHotKeyRef = pauseRef
                self.onPause = onPause
                isPauseRegistered = true
            } else {
                isPauseRegistered = false
            }
        } else {
            isPauseRegistered = false
        }

        if stopEnabledAndValid {
            var stopRef: EventHotKeyRef?
            let stopID = EventHotKeyID(signature: Self.hotKeySignature, id: Self.stopHotKeyID)
            let stopStatus = RegisterEventHotKey(
                stopBinding.keyCode,
                stopBinding.carbonModifiers,
                stopID,
                GetApplicationEventTarget(),
                0,
                &stopRef
            )
            if stopStatus == noErr, let stopRef {
                stopHotKeyRef = stopRef
                self.onStop = onStop
                isStopRegistered = true
            } else {
                isStopRegistered = false
            }
        } else {
            isStopRegistered = false
        }

        isRegistered = pauseHotKeyRef != nil || stopHotKeyRef != nil
        removeEventHandlerIfUnused()

        return (!pauseBinding.enabled || isPauseRegistered) && (!stopBinding.enabled || isStopRegistered)
    }

    func unregisterRecordingHotKeys() {
        var refs: [EventHotKeyRef] = []
        if let pauseHotKeyRef {
            refs.append(pauseHotKeyRef)
            self.pauseHotKeyRef = nil
        }
        if let stopHotKeyRef {
            refs.append(stopHotKeyRef)
            self.stopHotKeyRef = nil
        }
        onPause = nil
        onStop = nil
        isPauseRegistered = false
        isStopRegistered = false
        isRegistered = false

        var handlerRef: EventHandlerRef?
        var context: Unmanaged<CallbackContext>?
        if !isScratchpadHotKeyRegistered {
            handlerRef = eventHandlerRef
            context = eventHandlerContext
            eventHandlerRef = nil
            eventHandlerContext = nil
        }
        if !refs.isEmpty || handlerRef != nil || context != nil {
            Self.teardownCarbonHandles(hotKeyRefs: refs, eventHandlerRef: handlerRef, context: context)
        }
    }

    func unregisterAll() {
        unregisterRecordingHotKeys()
        unregisterScratchpadHotKey()
        if eventHandlerRef != nil || eventHandlerContext != nil {
            let handlerRef = eventHandlerRef
            let context = eventHandlerContext
            eventHandlerRef = nil
            eventHandlerContext = nil
            Self.teardownCarbonHandles(hotKeyRefs: [], eventHandlerRef: handlerRef, context: context)
        }
    }

    deinit {
        unregisterAll()
    }
}
