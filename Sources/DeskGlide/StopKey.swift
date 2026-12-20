import AppKit
import Carbon

/// No event tap or input monitoring. The Carbon shortcut is reserved while the host runs.
final class StopKey {
    var stop: () -> Void = {}
    private var key: EventHotKeyRef?
    private var handler: EventHandlerRef?
    var active: Bool { key != nil && handler != nil }
    init() {
        var type = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let id = EventHotKeyID(signature: 0x4447_4C44, id: 143)
        let result = InstallEventHandler(
            GetApplicationEventTarget(),
            { _, event, context in
                guard let event, let context else { return OSStatus(eventNotHandledErr) }
                var id = EventHotKeyID()
                guard
                    GetEventParameter(
                        event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                        nil, MemoryLayout<EventHotKeyID>.size, nil, &id) == noErr,
                    id.signature == 0x4447_4C44, id.id == 143
                else { return OSStatus(eventNotHandledErr) }
                Unmanaged<StopKey>.fromOpaque(context).takeUnretainedValue().stop()
                return noErr
            }, 1, &type, Unmanaged.passUnretained(self).toOpaque(), &handler)
        guard result == noErr else { return }
        RegisterEventHotKey(
            UInt32(kVK_ANSI_G), UInt32(controlKey | optionKey), id, GetApplicationEventTarget(), 0, &key)
    }
    deinit {
        if let key { UnregisterEventHotKey(key) }
        if let handler { RemoveEventHandler(handler) }
    }
}
