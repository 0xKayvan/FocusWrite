#if os(macOS)
import AppKit
import Carbon.HIToolbox

@MainActor
final class GlobalShortcuts {
    private struct Registration {
        let id: UInt32
        let reference: EventHotKeyRef
        let shortcut: DesktopShortcut
    }

    private static let signature: OSType = 0x46575254 // FWRT
    private var registrations: [DesktopAction: Registration] = [:]
    private var handler: EventHandlerRef?
    private var nextID: UInt32 = 0
    var onAction: ((DesktopAction) -> Void)?

    func register(_ shortcut: DesktopShortcut, for action: DesktopAction) -> Bool {
        if registrations[action]?.shortcut.matches(shortcut) == true { return true }
        guard !registrations.values.contains(where: { $0.shortcut.matches(shortcut) }), installHandler() else { return false }

        nextID += 1
        var reference: EventHotKeyRef?
        let hotKeyID = EventHotKeyID(signature: Self.signature, id: nextID)
        let status = RegisterEventHotKey(shortcut.keyCode, shortcut.modifiers, hotKeyID, GetApplicationEventTarget(),
                                         UInt32(kEventHotKeyExclusive), &reference)
        guard status == noErr, let reference else { return false }
        if let previous = registrations[action] { UnregisterEventHotKey(previous.reference) }
        registrations[action] = Registration(id: nextID, reference: reference, shortcut: shortcut)
        return true
    }

    func stop() {
        for registration in registrations.values { UnregisterEventHotKey(registration.reference) }
        registrations.removeAll()
        if let handler { RemoveEventHandler(handler) }
        handler = nil
    }

    private func installHandler() -> Bool {
        guard handler == nil else { return true }
        var eventType = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let status = InstallEventHandler(GetApplicationEventTarget(), { _, event, userData in
            guard let event, let userData else { return OSStatus(eventNotHandledErr) }
            var identifier = EventHotKeyID()
            let result = GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                                           nil, MemoryLayout<EventHotKeyID>.size, nil, &identifier)
            guard result == noErr else { return OSStatus(eventNotHandledErr) }
            return MainActor.assumeIsolated {
                let shortcuts = Unmanaged<GlobalShortcuts>.fromOpaque(userData).takeUnretainedValue()
                return shortcuts.perform(identifier)
            }
        }, 1, &eventType, Unmanaged.passUnretained(self).toOpaque(), &handler)
        return status == noErr
    }

    private func perform(_ identifier: EventHotKeyID) -> OSStatus {
        guard identifier.signature == Self.signature,
              let action = registrations.first(where: { $0.value.id == identifier.id })?.key else {
            return OSStatus(eventNotHandledErr)
        }
        onAction?(action)
        return noErr
    }
}
#endif
