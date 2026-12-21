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

    private var eventHandlerRef: EventHandlerRef?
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
        let userData = Unmanaged.passUnretained(self).toOpaque()
        var handlerRef: EventHandlerRef?
        let handlerStatus = InstallEventHandler(
            GetApplicationEventTarget(),
            { _, event, userData -> OSStatus in
                guard let event, let userData else {
                    return OSStatus(eventNotHandledErr)
                }
                let manager = Unmanaged<GlobalHotKeyManager>.fromOpaque(userData).takeUnretainedValue()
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
            return false
        }
        eventHandlerRef = handlerRef
        return true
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
        scratchpadHotKeyRef = scratchpadRef
        guard scratchpadStatus == noErr, scratchpadRef != nil else {
            unregisterScratchpadHotKey()
            return false
        }

        isScratchpadHotKeyRegistered = true
        return true
    }

    func unregisterScratchpadHotKey() {
        if let scratchpadHotKeyRef {
            UnregisterEventHotKey(scratchpadHotKeyRef)
            self.scratchpadHotKeyRef = nil
        }
        onToggleScratchpad = nil
        isScratchpadHotKeyRegistered = false
        if !isRegistered, let eventHandlerRef {
            RemoveEventHandler(eventHandlerRef)
            self.eventHandlerRef = nil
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

        guard ensureEventHandlerInstalled() else {
            unregisterRecordingHotKeys()
            return false
        }

        if pauseBinding.enabled {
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

        if stopBinding.enabled {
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
        if !isRegistered && !isScratchpadHotKeyRegistered, let eventHandlerRef {
            RemoveEventHandler(eventHandlerRef)
            self.eventHandlerRef = nil
        }

        return (!pauseBinding.enabled || isPauseRegistered) && (!stopBinding.enabled || isStopRegistered)
    }

    func unregisterRecordingHotKeys() {
        if let pauseHotKeyRef {
            UnregisterEventHotKey(pauseHotKeyRef)
            self.pauseHotKeyRef = nil
        }
        if let stopHotKeyRef {
            UnregisterEventHotKey(stopHotKeyRef)
            self.stopHotKeyRef = nil
        }
        onPause = nil
        onStop = nil
        isPauseRegistered = false
        isStopRegistered = false
        isRegistered = false
        if !isScratchpadHotKeyRegistered, let eventHandlerRef {
            RemoveEventHandler(eventHandlerRef)
            self.eventHandlerRef = nil
        }
    }

    func unregisterAll() {
        unregisterRecordingHotKeys()
        unregisterScratchpadHotKey()
        if let eventHandlerRef {
            RemoveEventHandler(eventHandlerRef)
            self.eventHandlerRef = nil
        }
    }

    deinit {
        unregisterAll()
    }
}
