import Carbon.HIToolbox
import Foundation

/// Shortcuts that work in every app. This API needs no Accessibility permission.
@MainActor
final class HotKeys {
    enum Action {
        case profile(Int)
        case brighter
        case darker
    }

    static let modifierLabel = "⌃⌥⌘"
    static let profileKeys = [kVK_ANSI_1, kVK_ANSI_2, kVK_ANSI_3, kVK_ANSI_4, kVK_ANSI_5, kVK_ANSI_6]

    private static var actions: [UInt32: Action] = [:]
    private static var handler: ((Action) -> Void)?
    private var references: [EventHotKeyRef?] = []

    init(handler: @escaping (Action) -> Void) {
        Self.handler = handler
        var kind = EventTypeSpec(eventClass: OSType(kEventClassKeyboard),
                                 eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, event, _ in
            var key = EventHotKeyID()
            let status = GetEventParameter(event, EventParamName(kEventParamDirectObject),
                                           EventParamType(typeEventHotKeyID), nil,
                                           MemoryLayout<EventHotKeyID>.size, nil, &key)
            guard status == noErr else { return status }
            let id = key.id
            Task { @MainActor in HotKeys.fire(id) }
            return noErr
        }, 1, &kind, nil, nil)

        for (index, code) in Self.profileKeys.enumerated() { register(code, .profile(index)) }
        register(kVK_UpArrow, .brighter)
        register(kVK_DownArrow, .darker)
    }

    private static func fire(_ id: UInt32) {
        if let action = actions[id] { handler?(action) }
    }

    private func register(_ code: Int, _ action: Action) {
        let id = UInt32(Self.actions.count + 1)
        Self.actions[id] = action
        var reference: EventHotKeyRef?
        // Fails quietly if another app already owns the shortcut.
        RegisterEventHotKey(UInt32(code), UInt32(controlKey | optionKey | cmdKey),
                            EventHotKeyID(signature: 0x4348_414D, id: id),
                            GetApplicationEventTarget(), 0, &reference)
        references.append(reference)
    }
}
