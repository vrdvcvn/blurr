import Carbon.HIToolbox

/// System-wide shortcuts. They are the way out when the menu is hidden under the overlay.
final class HotKeys {
    private(set) var allRegistered = false
    private let onSetBase: () -> Void
    private let onToggle: () -> Void
    private var references: [EventHotKeyRef?] = []
    private var handler: EventHandlerRef?

    init(onSetBase: @escaping () -> Void, onToggle: @escaping () -> Void) {
        self.onSetBase = onSetBase
        self.onToggle = onToggle

        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let installed = InstallEventHandler(GetApplicationEventTarget(), { _, event, context in
            guard let context else { return noErr }
            var id = EventHotKeyID()
            GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                              nil, MemoryLayout<EventHotKeyID>.size, nil, &id)
            let keys = Unmanaged<HotKeys>.fromOpaque(context).takeUnretainedValue()
            if id.id == 1 { keys.onSetBase() } else if id.id == 2 { keys.onToggle() }
            return noErr
        }, 1, &spec, Unmanaged.passUnretained(self).toOpaque(), &handler)

        let results = [(kVK_ANSI_B, UInt32(1)), (kVK_ANSI_O, UInt32(2))].map { key, number -> OSStatus in
            var reference: EventHotKeyRef?
            let status = RegisterEventHotKey(UInt32(key), UInt32(controlKey | optionKey | cmdKey),
                                             EventHotKeyID(signature: OSType(0x424C_5552), id: number),
                                             GetApplicationEventTarget(), 0, &reference)
            references.append(reference)
            return status
        }
        allRegistered = installed == noErr && results.allSatisfy { $0 == noErr }
    }
}
