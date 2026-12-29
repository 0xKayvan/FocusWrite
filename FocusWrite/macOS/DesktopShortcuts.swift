#if os(macOS)
import AppKit
import Carbon.HIToolbox

enum DesktopAction: String, CaseIterable, Identifiable {
    case openEditor = "Open FocusWrite"
    case newMiniNote = "New Mini Note"

    var id: Self { self }

    var defaultShortcut: DesktopShortcut {
        let modifiers = UInt32(controlKey | optionKey | cmdKey)
        switch self {
        case .openEditor: return DesktopShortcut(keyCode: UInt32(kVK_ANSI_F), modifiers: modifiers, key: "F")
        case .newMiniNote: return DesktopShortcut(keyCode: UInt32(kVK_ANSI_N), modifiers: modifiers, key: "N")
        }
    }
}

struct DesktopShortcut: Codable {
    let keyCode: UInt32
    let modifiers: UInt32
    let key: String

    var label: String {
        let modifierLabels = [(controlKey, "⌃"), (optionKey, "⌥"), (shiftKey, "⇧"), (cmdKey, "⌘")]
        return modifierLabels.compactMap { modifiers & UInt32($0.0) != 0 ? $0.1 : nil }.joined() + key
    }

    func matches(_ other: Self) -> Bool {
        keyCode == other.keyCode && modifiers == other.modifiers
    }

    static func capture(_ event: NSEvent) -> Self? {
        let flags = event.modifierFlags
        guard !flags.intersection([.control, .option, .command]).isEmpty else { return nil }
        var modifiers: UInt32 = 0
        if flags.contains(.control) { modifiers |= UInt32(controlKey) }
        if flags.contains(.option) { modifiers |= UInt32(optionKey) }
        if flags.contains(.shift) { modifiers |= UInt32(shiftKey) }
        if flags.contains(.command) { modifiers |= UInt32(cmdKey) }

        let key: String
        switch Int(event.keyCode) {
        case kVK_Space: key = "Space"
        case kVK_Tab: key = "Tab"
        case kVK_Return, kVK_ANSI_KeypadEnter: key = "Return"
        case kVK_Delete: key = "Delete"
        case kVK_Escape: key = "Esc"
        case kVK_LeftArrow: key = "←"
        case kVK_RightArrow: key = "→"
        case kVK_UpArrow: key = "↑"
        case kVK_DownArrow: key = "↓"
        default:
            guard let characters = event.charactersIgnoringModifiers, characters.count == 1,
                  let scalar = characters.unicodeScalars.first else { return nil }
            let value = Int(scalar.value)
            if (NSF1FunctionKey...NSF20FunctionKey).contains(value) {
                key = "F\(value - NSF1FunctionKey + 1)"
            } else {
                guard !CharacterSet.controlCharacters.contains(scalar), !(0xF700...0xF8FF).contains(value) else { return nil }
                key = characters.uppercased()
            }
        }
        return DesktopShortcut(keyCode: UInt32(event.keyCode), modifiers: modifiers, key: key)
    }
}

@MainActor
final class DesktopShortcuts {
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
                let shortcuts = Unmanaged<DesktopShortcuts>.fromOpaque(userData).takeUnretainedValue()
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
