import Carbon
import Foundation
import SwiftClipCore

public final class GlobalHotkeyManager {
    public enum HotkeySlot: UInt32, CaseIterable {
        case togglePanel = 1
        case pasteNextQueue = 2
    }

    private static let signature: OSType = 0x5343_4C50 // 'SCLP'

    private var hotKeyRefs: [HotkeySlot: EventHotKeyRef] = [:]
    private var handlers: [HotkeySlot: () -> Void] = [:]
    private var eventHandlerRef: EventHandlerRef?

    public init() {}

    deinit {
        unregisterAll()
    }

    @discardableResult
    public func register(
        slot: HotkeySlot = .togglePanel,
        config: HotkeyConfig,
        onTrigger: @escaping () -> Void
    ) -> Bool {
        ensureEventHandlerInstalled()
        unregister(slot: slot)
        handlers[slot] = onTrigger

        let id = EventHotKeyID(signature: Self.signature, id: slot.rawValue)
        var ref: EventHotKeyRef?
        let status = RegisterEventHotKey(
            config.keyCode,
            config.modifiers,
            id,
            GetApplicationEventTarget(),
            0,
            &ref
        )
        if status == noErr, let ref {
            hotKeyRefs[slot] = ref
            return true
        }
        return false
    }

    public func unregister(slot: HotkeySlot) {
        if let ref = hotKeyRefs.removeValue(forKey: slot) {
            UnregisterEventHotKey(ref)
        }
        handlers.removeValue(forKey: slot)
    }

    public func unregisterAll() {
        for (_, ref) in hotKeyRefs {
            UnregisterEventHotKey(ref)
        }
        hotKeyRefs.removeAll()
        handlers.removeAll()
        if let handler = eventHandlerRef {
            RemoveEventHandler(handler)
            eventHandlerRef = nil
        }
    }

    private func ensureEventHandlerInstalled() {
        guard eventHandlerRef == nil else { return }

        var eventType = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )

        let selfPtr = Unmanaged.passUnretained(self).toOpaque()
        _ = InstallEventHandler(
            GetApplicationEventTarget(),
            { _, eventRef, userData -> OSStatus in
                guard let userData, let eventRef else { return OSStatus(eventNotHandledErr) }
                var hotKeyID = EventHotKeyID()
                let status = GetEventParameter(
                    eventRef,
                    EventParamName(kEventParamDirectObject),
                    EventParamType(typeEventHotKeyID),
                    nil,
                    MemoryLayout<EventHotKeyID>.size,
                    nil,
                    &hotKeyID
                )
                guard status == noErr,
                      hotKeyID.signature == GlobalHotkeyManager.signature,
                      let slot = HotkeySlot(rawValue: hotKeyID.id) else {
                    return OSStatus(eventNotHandledErr)
                }
                let manager = Unmanaged<GlobalHotkeyManager>.fromOpaque(userData).takeUnretainedValue()
                DispatchQueue.main.async {
                    manager.handlers[slot]?()
                }
                return noErr
            },
            1,
            &eventType,
            selfPtr,
            &eventHandlerRef
        )
    }
}
